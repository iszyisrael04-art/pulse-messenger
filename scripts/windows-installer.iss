# Pulse for Windows — branded, modern Inno Setup installer.
[Setup]
AppId={{30F995AC-7AEE-4CB1-8CC4-5F046026F024}
AppName=Pulse
AppVersion=0.1.0
AppPublisher=Pulse
AppPublisherURL=https://github.com/iszyisrael04-art/pulse-messenger
AppSupportURL=https://github.com/iszyisrael04-art/pulse-messenger/issues
AppUpdatesURL=https://github.com/iszyisrael04-art/pulse-messenger/releases
DefaultDirName={localappdata}\Programs\Pulse
DefaultGroupName=Pulse
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..\dist
OutputBaseFilename=Pulse-0.1.0-Windows-Setup
SetupIconFile=..\assets\branding\pulse.ico
UninstallDisplayIcon={app}\Pulse.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
WizardResizable=no
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
CloseApplications=yes
RestartApplications=no
SetupLogging=yes
Uninstallable=yes

[Messages]
WelcomeLabel1=Welcome to Pulse
WelcomeLabel2=Your space to connect, share and create.\n\nThis wizard will guide you through installing Pulse on your Windows PC.
ReadyLabel1=Ready to install Pulse
ReadyLabel2=Setup is ready to install Pulse on your computer.\n\nClick Install to continue.
InstallingLabel=Please wait while Pulse is installed on your computer.
FinishedHeadingLabel=Pulse is ready
FinishedLabel=Pulse has been installed successfully.\n\nClick Finish to launch Pulse and get started.

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Pulse"; Filename: "{app}\Pulse.exe"
Name: "{autodesktop}\Pulse"; Filename: "{app}\Pulse.exe"; Tasks: desktopicon

[Tasks]
Name: "desktopicon"; Description: "Create a Pulse desktop shortcut"; GroupDescription: "Additional shortcuts:"; Flags: unchecked

[Run]
Filename: "{app}\Pulse.exe"; Description: "Launch Pulse now"; Flags: nowait postinstall skipifsilent
