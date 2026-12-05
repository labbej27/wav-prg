/* wavshim : sous-ensemble de l'API d'Audio File Library, limité aux fichiers
   WAV PCM, pour faire tourner Audiotap / WAV-PRG sur macOS sans la
   bibliothèque complète (absente de Homebrew).

   Audiotap demande au système « libaudiofile.1.dylib » avec dlopen() puis
   ces 19 fonctions. Côté programme, les échantillons sont des entiers
   signés de 32 bits en mono ; côté fichier, du PCM 8 bits non signé ou
   16/24/32 bits signé, mono ou multicanal (moyenne des canaux en lecture).

   (c) 2026 LABBEJ27 - licence LGPL 2.1 ou ultérieure, comme libaudiotap. */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>

#define AF_DEFAULT_TRACK 1001
#define AF_FILE_WAVE 4
#define AF_SAMPFMT_TWOSCOMP 401
#define AF_SAMPFMT_UNSIGNED 402

typedef int64_t AFframecount;
typedef int64_t AFfileoffset;

struct _AFfilesetup {
    int format, channels, sampfmt, bits;
    double rate;
};

struct _AFfilehandle {
    FILE *f;
    int writing;
    int channels, sampfmt, bits;      /* format du fichier */
    double rate;
    int64_t frames, pos;              /* en trames */
    long data_start;
    int vchannels, vsampfmt, vbits;   /* format vu par le programme */
};

typedef struct _AFfilesetup *AFfilesetup;
typedef struct _AFfilehandle *AFfilehandle;

AFfilesetup afNewFileSetup(void)
{
    AFfilesetup s = calloc(1, sizeof *s);
    if (s) {
        s->format = AF_FILE_WAVE;
        s->channels = 1;
        s->sampfmt = AF_SAMPFMT_TWOSCOMP;
        s->bits = 16;
        s->rate = 44100;
    }
    return s;
}

void afFreeFileSetup(AFfilesetup s) { free(s); }
void afInitFileFormat(AFfilesetup s, int format) { if (s) s->format = format; }
void afInitChannels(AFfilesetup s, int track, int n) { (void)track; if (s) s->channels = n; }
void afInitRate(AFfilesetup s, int track, double rate) { (void)track; if (s) s->rate = rate; }
void afInitSampleFormat(AFfilesetup s, int track, int fmt, int bits)
{
    (void)track;
    if (s) { s->sampfmt = fmt; s->bits = bits; }
}

static void put16(unsigned char *p, unsigned v) { p[0] = v & 255; p[1] = v >> 8; }
static void put32(unsigned char *p, uint32_t v) { put16(p, v & 0xFFFF); put16(p + 2, v >> 16); }
static unsigned get16(const unsigned char *p) { return p[0] | p[1] << 8; }
static uint32_t get32(const unsigned char *p) { return get16(p) | (uint32_t)get16(p + 2) << 16; }

static int frame_bytes(AFfilehandle h) { return h->channels * ((h->bits + 7) / 8); }

static int write_header(AFfilehandle h)
{
    unsigned char hd[44];
    uint32_t data = (uint32_t)(h->frames * frame_bytes(h));
    memcpy(hd, "RIFF", 4); put32(hd + 4, 36 + data);
    memcpy(hd + 8, "WAVEfmt ", 8); put32(hd + 16, 16);
    put16(hd + 20, 1); put16(hd + 22, h->channels);
    put32(hd + 24, (uint32_t)h->rate); put32(hd + 28, (uint32_t)h->rate * frame_bytes(h));
    put16(hd + 32, frame_bytes(h)); put16(hd + 34, h->bits);
    memcpy(hd + 36, "data", 4); put32(hd + 40, data);
    return fseek(h->f, 0, SEEK_SET) == 0 && fwrite(hd, 44, 1, h->f) == 1;
}

static int read_header(AFfilehandle h)
{
    unsigned char b[12], c[8], fmt[16];
    int have_fmt = 0;
    if (fread(b, 12, 1, h->f) != 1 || memcmp(b, "RIFF", 4) || memcmp(b + 8, "WAVE", 4))
        return 0;
    while (fread(c, 8, 1, h->f) == 1) {
        uint32_t size = get32(c + 4);
        if (!memcmp(c, "fmt ", 4)) {
            if (size < 16 || fread(fmt, 16, 1, h->f) != 1)
                return 0;
            if (get16(fmt) != 1 && get16(fmt) != 0xFFFE)      /* PCM seulement */
                return 0;
            h->channels = get16(fmt + 2);
            h->rate = get32(fmt + 4);
            h->bits = get16(fmt + 14);
            h->sampfmt = h->bits == 8 ? AF_SAMPFMT_UNSIGNED : AF_SAMPFMT_TWOSCOMP;
            have_fmt = 1;
            fseek(h->f, (long)(size - 16 + (size & 1)), SEEK_CUR);
        } else if (!memcmp(c, "data", 4)) {
            if (!have_fmt || h->channels < 1 || h->bits < 8 || h->bits > 32)
                return 0;
            h->data_start = ftell(h->f);
            h->frames = size / frame_bytes(h);
            return 1;
        } else {
            fseek(h->f, (long)(size + (size & 1)), SEEK_CUR);
        }
    }
    return 0;
}

static AFfilehandle open_stream(FILE *f, const char *mode, AFfilesetup s)
{
    AFfilehandle h;
    if (!f)
        return NULL;
    h = calloc(1, sizeof *h);
    if (!h) { fclose(f); return NULL; }
    h->f = f;
    h->writing = mode[0] == 'w';
    if (h->writing) {
        struct _AFfilesetup d = { AF_FILE_WAVE, 1, AF_SAMPFMT_TWOSCOMP, 16, 44100 };
        if (!s) s = &d;
        if (s->format != AF_FILE_WAVE) { fclose(f); free(h); return NULL; }
        h->channels = s->channels; h->sampfmt = s->sampfmt; h->bits = s->bits; h->rate = s->rate;
        if (!write_header(h)) { fclose(f); free(h); return NULL; }
        h->data_start = 44;
    } else if (!read_header(h)) {
        fclose(f); free(h); return NULL;
    }
    h->vchannels = h->channels;
    h->vsampfmt = h->sampfmt;
    h->vbits = h->bits;
    return h;
}

AFfilehandle afOpenFile(const char *name, const char *mode, AFfilesetup s)
{
    return open_stream(fopen(name, mode[0] == 'w' ? "w+b" : "rb"), mode, s);
}

AFfilehandle afOpenFD(int fd, const char *mode, AFfilesetup s)
{
    return open_stream(fdopen(fd, mode[0] == 'w' ? "w+b" : "rb"), mode, s);
}

int afCloseFile(AFfilehandle h)
{
    int ok = 1;
    if (!h) return -1;
    if (h->writing) ok = write_header(h);
    if (fclose(h->f)) ok = 0;
    free(h);
    return ok ? 0 : -1;
}

int afSetVirtualChannels(AFfilehandle h, int track, int n)
{
    (void)track;
    if (!h || n != 1) return -1;          /* Audiotap ne demande que du mono */
    h->vchannels = n;
    return 0;
}

int afSetVirtualSampleFormat(AFfilehandle h, int track, int fmt, int bits)
{
    (void)track;
    if (!h || fmt != AF_SAMPFMT_TWOSCOMP || bits != 32) return -1;
    h->vsampfmt = fmt;
    h->vbits = bits;
    return 0;
}

float afGetVirtualFrameSize(AFfilehandle h, int track, int expand3to4)
{
    (void)track; (void)expand3to4;
    return h ? (float)(h->vchannels * ((h->vbits + 7) / 8)) : -1;
}

void afGetSampleFormat(AFfilehandle h, int track, int *fmt, int *bits)
{
    (void)track;
    if (fmt) *fmt = h ? h->sampfmt : -1;
    if (bits) *bits = h ? h->bits : -1;
}

AFframecount afGetFrameCount(AFfilehandle h, int track) { (void)track; return h ? h->frames : -1; }
double afGetRate(AFfilehandle h, int track) { (void)track; return h ? h->rate : -1; }
AFfileoffset afTellFrame(AFfilehandle h, int track) { (void)track; return h ? h->pos : -1; }

AFframecount afSeekFrame(AFfilehandle h, int track, AFframecount off)
{
    (void)track;
    if (!h || off < 0 || (!h->writing && off > h->frames)) return -1;
    if (fseek(h->f, h->data_start + (long)(off * frame_bytes(h)), SEEK_SET)) return -1;
    h->pos = off;
    return off;
}

/* entier signé 32 bits (virtuel) -> échantillon du fichier, et retour */
static void encode(AFfilehandle h, int32_t v, unsigned char *p)
{
    int i, n = (h->bits + 7) / 8;
    if (h->bits == 8) { p[0] = (unsigned char)((v >> 24) + 128); return; }
    for (i = 0; i < n; ++i) p[i] = (unsigned char)((uint32_t)v >> (8 * (4 - n + i)));
}

static int32_t decode(AFfilehandle h, const unsigned char *p)
{
    int i, n = (h->bits + 7) / 8;
    uint32_t v = 0;
    if (h->bits == 8) return (int32_t)((uint32_t)(p[0] - 128) << 24);
    for (i = 0; i < n; ++i) v |= (uint32_t)p[i] << (8 * (4 - n + i));
    return (int32_t)v;
}

int afWriteFrames(AFfilehandle h, int track, const void *buf, int count)
{
    const int32_t *in = buf;
    unsigned char frame[64];
    int i, c, w = (h->bits + 7) / 8;
    (void)track;
    if (!h || !h->writing || frame_bytes(h) > (int)sizeof frame) return -1;
    for (i = 0; i < count; ++i) {
        for (c = 0; c < h->channels; ++c)
            encode(h, in[i], frame + c * w);
        if (fwrite(frame, frame_bytes(h), 1, h->f) != 1) break;
        if (++h->pos > h->frames) h->frames = h->pos;
    }
    return i;
}

int afReadFrames(AFfilehandle h, int track, void *buf, int count)
{
    int32_t *out = buf;
    unsigned char frame[64];
    int i, c, w = (h->bits + 7) / 8;
    (void)track;
    if (!h || h->writing || frame_bytes(h) > (int)sizeof frame) return -1;
    for (i = 0; i < count && h->pos < h->frames; ++i) {
        int64_t sum = 0;
        if (fread(frame, frame_bytes(h), 1, h->f) != 1) break;
        for (c = 0; c < h->channels; ++c)
            sum += decode(h, frame + c * w);
        out[i] = (int32_t)(sum / h->channels);
        ++h->pos;
    }
    return i;
}
