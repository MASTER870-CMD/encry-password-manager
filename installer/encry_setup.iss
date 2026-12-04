; Inno Setup Script for ENCRY Password Manager
#define MyAppName "ENCRY Password Manager"
#define MyAppVersion "1.0.0"
#define MyAppPublisher "Shashank Gowda NB"
#define MyAppExeName "encry_password_manager.exe"

[Setup]
AppId={{8F9C3A2B-7E4D-4F1A-9C6E-2D5B8A1F3E7C}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL=https://github.com/MASTER870-CMD/encry-password-manager
AppSupportURL=https://github.com/MASTER870-CMD/encry-password-manager/issues
AppUpdatesURL=https://github.com/MASTER870-CMD/encry-password-manager/releases
AppCopyright=Copyright (C) 2026 {#MyAppPublisher}
VersionInfoCompany={#MyAppPublisher}
VersionInfoDescription={#MyAppName} Installer
VersionInfoProductName={#MyAppName}
VersionInfoCopyright=Copyright (C) 2026 {#MyAppPublisher}
DefaultDirName={autopf}\{#MyAppName}
DisableDirPage=no
DefaultGroupName={#MyAppName}
AllowNoIcons=yes
OutputDir=..\build\installer
OutputBaseFilename=ENCRY_Password_Manager_Setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayName={#MyAppName} (by {#MyAppPublisher})
UninstallDisplayIcon={app}\{#MyAppExeName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequiredOverridesAllowed=dialog

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Messages]
UninstallAppFullTitle=Uninstall {#MyAppName} — {#MyAppPublisher}
ConfirmUninstall=Are you sure you want to completely remove {#MyAppName} (by {#MyAppPublisher}) and all of its program components?%n%nYour encrypted .encry vault files in Documents\ENCRY Vaults will NOT be deleted.
UninstalledAll={#MyAppName} (by {#MyAppPublisher}) was successfully removed from your computer. Your encrypted .encry vault files remain safe.

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Dirs]
; Keep user vault files in Documents\ENCRY Vaults so app updates/uninstalls never touch them.
Name: "{userdocs}\ENCRY Vaults"; Flags: uninsneveruninstall

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\browser_extension\*"; DestDir: "{app}\browser_extension"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\{cm:UninstallProgram,{#MyAppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent
