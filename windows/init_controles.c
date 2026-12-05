/* init_controles.c : ajouté à wavprg.exe par windows/build.sh.

   L'interface de WAV-PRG utilise des contrôles communs (barres de progression,
   arborescence, boutons +/-) sans appeler InitCommonControlsEx : sur les
   anciens Windows, comctl32 était chargé par ricochet. Ce constructeur les
   enregistre avant WinMain, sans toucher au code d'origine.

   (c) 2026 LABBEJ27 - GPL 2 ou ultérieure, comme WAV-PRG. */
#include <windows.h>
#include <commctrl.h>

__attribute__((constructor))
static void init_controles(void)
{
    INITCOMMONCONTROLSEX icc = {
        sizeof icc,
        ICC_STANDARD_CLASSES | ICC_PROGRESS_CLASS | ICC_UPDOWN_CLASS |
        ICC_TREEVIEW_CLASSES | ICC_BAR_CLASSES
    };
    InitCommonControlsEx(&icc);
}
