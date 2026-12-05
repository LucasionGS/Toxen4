; Inno Setup script for the Toxen 4 Windows installer.
; Unsigned and per-user: installs to %LOCALAPPDATA%\Programs\Toxen without asking for administrator rights,
; adds a Start menu entry and registers the toxen:// scheme for the current user.
;
; Build, after `flutter build windows --release`, from the repository root:
;   iscc /DAppVersion=4.0.0-alpha.0 windows\installer\toxen4.iss
; Output: dist\toxen4-<AppVersion>-windows-x64-setup.exe
;
; The in-app updater runs the installer with /VERYSILENT /SUPPRESSMSGBOXES /NORESTART. It closes a running Toxen
; and the installer starts it again (see [Run]).

#ifndef AppVersion
  #error Pass the version with /DAppVersion=x.y.z[-prerelease], for example /DAppVersion=4.0.0-alpha.0
#endif

; Windows version resources only take numbers, so 4.0.0-alpha.0 becomes 4.0.0.0
#define AppNumericVersion Copy(AppVersion, 1, Pos("-", AppVersion + "-") - 1) + ".0"
#define AppExe "toxen.exe"

[Setup]
AppId={{AB028867-E556-4E1B-A536-46EBCFEA0BE5}
AppName=Toxen
AppVersion={#AppVersion}
AppVerName=Toxen {#AppVersion}
AppPublisher=Lucasion
AppPublisherURL=https://github.com/LucasionGS/Toxen4
AppSupportURL=https://github.com/LucasionGS/Toxen4/issues
AppUpdatesURL=https://github.com/LucasionGS/Toxen4/releases
VersionInfoVersion={#AppNumericVersion}
DefaultDirName={autopf}\Toxen
DefaultGroupName=Toxen
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\..\dist
OutputBaseFilename=toxen4-{#AppVersion}-windows-x64-setup
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExe}
LicenseFile=..\..\LICENSE
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Toxen"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\Toxen"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Registry]
; toxen:// links open Toxen (HKCU, so no administrator rights are needed)
Root: HKCU; Subkey: "Software\Classes\toxen"; ValueType: string; ValueName: ""; ValueData: "URL:Toxen"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\toxen"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKCU; Subkey: "Software\Classes\toxen\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\{#AppExe},0"
Root: HKCU; Subkey: "Software\Classes\toxen\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#AppExe}"" ""%1"""

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,Toxen}"; Flags: nowait postinstall skipifsilent
; A silent update (the in-app updater) has no finish page, so start Toxen again here
Filename: "{app}\{#AppExe}"; Flags: nowait; Check: WizardSilent
