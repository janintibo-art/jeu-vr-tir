; Installeur Windows de CHARNIER (fabriqué par GitHub avec NSIS, voir
; .github/workflows/build.yml). Pour le fabriquer à la main :
;   makensis -DVERSION=0.25 -DEXE=../../build/jeu_vr_tir.exe charnier.nsi
; Les images (logo, icône) sont dans assets/logo/installeur/.

Unicode true
SetCompressor /SOLID lzma

!ifndef VERSION
  !define VERSION "0.25"
!endif
!ifndef EXE
  !define EXE "../../build/jeu_vr_tir.exe"
!endif
!define NOM "CHARNIER"
!define IMG "../../assets/logo/installeur"
!define CLE "Software\Microsoft\Windows\CurrentVersion\Uninstall\Charnier"

Name "${NOM}"
Caption "${NOM} : installation"
OutFile "Installer_CHARNIER.exe"
InstallDir "$LOCALAPPDATA\Programs\Charnier"
InstallDirRegKey HKCU "Software\Charnier" "Dossier"
RequestExecutionLevel user
BrandingText "${NOM} ${VERSION}"

!include "MUI2.nsh"
!include "nsDialogs.nsh"

; --- Les cris (sons du jeu retravaillés) ---
; Joués par Windows (PlaySound) : un seul son à la fois.
!define SND_ASYNC_FICHIER 0x20001
!define SND_BOUCLE 0x20009
Var Muet
Var CaseMuet

!macro Joue fichier drapeaux
  StrCmp $Muet "1" +2
  System::Call 'winmm::PlaySoundW(w "$PLUGINSDIR\${fichier}", i 0, i ${drapeaux})'
!macroend
!macro Silence
  System::Call 'winmm::PlaySoundW(i 0, i 0, i 0)'
!macroend

!define MUI_ICON "${IMG}/icone.ico"
!define MUI_UNICON "${IMG}/icone.ico"
!define MUI_WELCOMEFINISHPAGE_BITMAP "${IMG}/cote.bmp"
!define MUI_UNWELCOMEFINISHPAGE_BITMAP "${IMG}/cote.bmp"
!define MUI_HEADERIMAGE
!define MUI_HEADERIMAGE_RIGHT
!define MUI_HEADERIMAGE_BITMAP "${IMG}/entete.bmp"
!define MUI_ABORTWARNING
!define MUI_CUSTOMFUNCTION_GUIINIT CrisDebut
!define MUI_CUSTOMFUNCTION_UNGUIINIT un.CrisDebut
!define MUI_ABORTWARNING_TEXT "Tu veux vraiment fuir avant d'entrer ?"

; --- Pages ---
!define MUI_WELCOMEPAGE_TITLE "Bienvenue dans le CHARNIER"
!define MUI_WELCOMEPAGE_TEXT "Sept niveaux sous terre : les caves, les catacombes, le sanctuaire du Gardien, les ruines, l'asile, le laboratoire secret... et le grand huit de l'horreur pour t'enfuir.$\r$\n$\r$\nArmé d'un pistolet, d'une hache et d'une lampe torche, résous les énigmes, massacre les morts qui marchent et abats les boss.$\r$\n$\r$\nSe joue avec un casque VR (Meta Quest par Link ou Air Link, ou tout casque SteamVR), ou sur l'écran au clavier et à la souris.$\r$\n$\r$\nDéconseillé aux âmes sensibles."
!define MUI_PAGE_CUSTOMFUNCTION_SHOW AccueilMontre
!define MUI_PAGE_CUSTOMFUNCTION_LEAVE AccueilQuitte
!insertmacro MUI_PAGE_WELCOME

!define MUI_PAGE_HEADER_TEXT "Comment jouer"
!define MUI_PAGE_HEADER_SUBTEXT "Les commandes, à lire avant de descendre."
!define MUI_LICENSEPAGE_TEXT_TOP "Fais défiler pour tout lire."
!define MUI_LICENSEPAGE_TEXT_BOTTOM "Clique sur Suivant quand tu es prêt."
!define MUI_LICENSEPAGE_BUTTON "&Suivant >"
!insertmacro MUI_PAGE_LICENSE "presentation.txt"

!insertmacro MUI_PAGE_DIRECTORY

!define MUI_COMPONENTSPAGE_NODESC
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_INSTFILES

!define MUI_FINISHPAGE_TITLE "Le CHARNIER t'attend"
!define MUI_FINISHPAGE_TEXT "L'installation est terminée.$\r$\n$\r$\nCasque branché : le jeu démarre en VR. Sinon, il se lance sur l'écran."
!define MUI_PAGE_CUSTOMFUNCTION_SHOW FinMontre
!define MUI_FINISHPAGE_RUN "$INSTDIR\Charnier.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Lancer CHARNIER maintenant"
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "French"

; --- Les sons pendant l'installation ---
Function CrisDebut
  InitPluginsDir
  SetOutPath "$PLUGINSDIR"
  File "${IMG}/accueil.wav"
  File "${IMG}/ambiance.wav"
  File "${IMG}/fin.wav"
  StrCpy $Muet "0"
  !insertmacro Joue "accueil.wav" ${SND_ASYNC_FICHIER}
FunctionEnd

Function .onGUIEnd
  !insertmacro Silence
FunctionEnd

; Une case « Couper les cris » sur la page d'accueil (pour ceux qui
; installent la nuit).
Function AccueilMontre
  ${NSD_CreateCheckbox} 120u -20u 190u 12u "Couper les cris et les bruits"
  Pop $CaseMuet
  SetCtlColors $CaseMuet "" "${MUI_BGCOLOR}"
  ${NSD_OnClick} $CaseMuet MuetClic
FunctionEnd

Function MuetClic
  ${NSD_GetState} $CaseMuet $0
  ${If} $0 == ${BST_CHECKED}
    StrCpy $Muet "1"
    !insertmacro Silence
  ${Else}
    StrCpy $Muet "0"
  ${EndIf}
FunctionEnd

; Après l'accueil : grognements sourds en boucle jusqu'à la fin.
Function AccueilQuitte
  !insertmacro Joue "ambiance.wav" ${SND_BOUCLE}
FunctionEnd

Function FinMontre
  !insertmacro Joue "fin.wav" ${SND_ASYNC_FICHIER}
FunctionEnd

Function un.CrisDebut
  InitPluginsDir
  SetOutPath "$PLUGINSDIR"
  File "${IMG}/fin.wav"
  StrCpy $Muet "0"
  !insertmacro Joue "fin.wav" ${SND_ASYNC_FICHIER}
FunctionEnd

; --- Ce qui est installé ---
Section "CHARNIER (le jeu)" SecJeu
  SectionIn RO
  SetOutPath "$INSTDIR"
  File "/oname=Charnier.exe" "${EXE}"
  File "${IMG}/icone.ico"
  WriteUninstaller "$INSTDIR\Desinstaller.exe"
  CreateDirectory "$SMPROGRAMS\CHARNIER"
  CreateShortcut "$SMPROGRAMS\CHARNIER\CHARNIER.lnk" "$INSTDIR\Charnier.exe" "" "$INSTDIR\icone.ico"
  CreateShortcut "$SMPROGRAMS\CHARNIER\CHARNIER (sans casque).lnk" "$INSTDIR\Charnier.exe" "--xr-mode off" "$INSTDIR\icone.ico"
  CreateShortcut "$SMPROGRAMS\CHARNIER\Désinstaller CHARNIER.lnk" "$INSTDIR\Desinstaller.exe"
  WriteRegStr HKCU "Software\Charnier" "Dossier" "$INSTDIR"
  WriteRegStr HKCU "${CLE}" "DisplayName" "CHARNIER"
  WriteRegStr HKCU "${CLE}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${CLE}" "Publisher" "Tibo"
  WriteRegStr HKCU "${CLE}" "DisplayIcon" "$INSTDIR\icone.ico"
  WriteRegStr HKCU "${CLE}" "UninstallString" '"$INSTDIR\Desinstaller.exe"'
  WriteRegDWORD HKCU "${CLE}" "NoModify" 1
  WriteRegDWORD HKCU "${CLE}" "NoRepair" 1
SectionEnd

Section "Raccourci sur le bureau" SecBureau
  CreateShortcut "$DESKTOP\CHARNIER.lnk" "$INSTDIR\Charnier.exe" "" "$INSTDIR\icone.ico"
SectionEnd

Section "Uninstall"
  Delete "$INSTDIR\Charnier.exe"
  Delete "$INSTDIR\icone.ico"
  Delete "$INSTDIR\Desinstaller.exe"
  RMDir "$INSTDIR"
  Delete "$DESKTOP\CHARNIER.lnk"
  RMDir /r "$SMPROGRAMS\CHARNIER"
  DeleteRegKey HKCU "${CLE}"
  DeleteRegKey HKCU "Software\Charnier"
SectionEnd
