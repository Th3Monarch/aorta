#ifndef AppVersion
  #define AppVersion "0.2.0"
#endif
#ifndef StageDir
  #define StageDir "..\..\dist\aorta-windows-x64"
#endif
#ifndef OutDir
  #define OutDir "..\..\dist"
#endif

[Setup]
AppId={{8C9E5B2A-4F6D-4A1E-9B7C-3D2E1F0A9B8C}
AppName=Aorta
AppVersion={#AppVersion}
AppVerName=Aorta {#AppVersion}
AppPublisher=Th3Monarch
AppPublisherURL=https://github.com/Th3Monarch/aorta
AppSupportURL=https://github.com/Th3Monarch/aorta/issues
AppUpdatesURL=https://github.com/Th3Monarch/aorta/releases
DefaultDirName={autopf}\Aorta
DefaultGroupName=Aorta
AllowNoIcons=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#OutDir}
OutputBaseFilename=Aorta-{#AppVersion}-windows-x64-setup
SetupIconFile=aorta.ico
UninstallDisplayIcon={app}\aorta.ico
WizardStyle=modern
WizardImageFile=wizard-sidebar.bmp
WizardSmallImageFile=wizard-header.bmp
Compression=lzma2/max
SolidCompression=yes
DisableProgramGroupPage=auto

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"
Name: "portuguese"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"
Name: "french"; MessagesFile: "compiler:Languages\French.isl"
Name: "german"; MessagesFile: "compiler:Languages\German.isl"

[CustomMessages]
english.LocalShortcut=Create "Aorta (Local Server + Client)" shortcut
spanish.LocalShortcut=Crear acceso directo "Aorta (Servidor Local + Cliente)"
portuguese.LocalShortcut=Criar atalho "Aorta (Servidor Local + Cliente)"
french.LocalShortcut=Créer le raccourci "Aorta (Serveur Local + Client)"
german.LocalShortcut=Verknüpfung "Aorta (Lokaler Server + Client)" erstellen
english.UrlScheme=Register aorta:// invite links
spanish.UrlScheme=Registrar enlaces de invitación aorta://
portuguese.UrlScheme=Registrar links de convite aorta://
french.UrlScheme=Enregistrer les liens d'invitation aorta://
german.UrlScheme=aorta:// Einladungslinks registrieren
english.LaunchAorta=Launch Aorta
spanish.LaunchAorta=Iniciar Aorta
portuguese.LaunchAorta=Iniciar Aorta
french.LaunchAorta=Lancer Aorta
german.LaunchAorta=Aorta starten

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"
Name: "localshortcut"; Description: "{cm:LocalShortcut}"; GroupDescription: "{cm:AdditionalIcons}"
Name: "urlscheme"; Description: "{cm:UrlScheme}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#StageDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "aorta.ico"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\Aorta"; Filename: "{app}\aorta.exe"; WorkingDir: "{app}"; IconFilename: "{app}\aorta.ico"; Comment: "Aorta — Native GPU Chat & Voice"
Name: "{group}\Aorta (Local Server + Client)"; Filename: "{app}\Start-Aorta.bat"; WorkingDir: "{app}"; IconFilename: "{app}\aorta.ico"; Tasks: localshortcut
Name: "{group}\Aorta Server"; Filename: "{app}\Start-Server.bat"; WorkingDir: "{app}"; IconFilename: "{app}\aorta.ico"
Name: "{group}\{cm:UninstallProgram,Aorta}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\Aorta"; Filename: "{app}\aorta.exe"; WorkingDir: "{app}"; IconFilename: "{app}\aorta.ico"; Tasks: desktopicon

[Registry]
Root: HKA; Subkey: "Software\Classes\aorta"; ValueType: string; ValueName: ""; ValueData: "URL:Aorta Protocol"; Flags: uninsdeletekey; Tasks: urlscheme
Root: HKA; Subkey: "Software\Classes\aorta"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""; Tasks: urlscheme
Root: HKA; Subkey: "Software\Classes\aorta\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\aorta.ico,0"; Tasks: urlscheme
Root: HKA; Subkey: "Software\Classes\aorta\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\aorta.exe"" ""%1"""; Tasks: urlscheme

[Run]
Filename: "{app}\aorta.exe"; Description: "{cm:LaunchAorta}"; Flags: nowait postinstall skipifsilent
