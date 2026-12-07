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

!define MUI_ICON "${IMG}/icone.ico"
!define MUI_UNICON "${IMG}/icone.ico"
!define MUI_WELCOMEFINISHPAGE_BITMAP "${IMG}/cote.bmp"
!define MUI_UNWELCOMEFINISHPAGE_BITMAP "${IMG}/cote.bmp"
!define MUI_HEADERIMAGE
!define MUI_HEADERIMAGE_RIGHT
!define MUI_HEADERIMAGE_BITMAP "${IMG}/entete.bmp"
!define MUI_ABORTWARNING
!define MUI_ABORTWARNING_TEXT "Tu veux vraiment fuir avant d'entrer ?"

; --- Pages ---
!define MUI_WELCOMEPAGE_TITLE "Bienvenue dans le CHARNIER"
!define MUI_WELCOMEPAGE_TEXT "Sept niveaux sous terre : les caves, les catacombes, le sanctuaire du Gardien, les ruines, l'asile, le laboratoire secret... et le grand huit de l'horreur pour t'enfuir.$\r$\n$\r$\nArmé d'un pistolet, d'une hache et d'une lampe torche, résous les énigmes, massacre les morts qui marchent et abats les boss.$\r$\n$\r$\nSe joue avec un casque VR (Meta Quest par Link ou Air Link, ou tout casque SteamVR), ou sur l'écran au clavier et à la souris.$\r$\n$\r$\nDéconseillé aux âmes sensibles."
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
!define MUI_FINISHPAGE_RUN "$INSTDIR\Charnier.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Lancer CHARNIER maintenant"
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "French"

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
