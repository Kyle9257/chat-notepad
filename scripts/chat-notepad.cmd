@echo off
setlocal
set "APP_ROOT=%LOCALAPPDATA%\ChatNotepad"
if not exist "%APP_ROOT%\active.txt" goto notInstalled
set /p "APP_VERSION=" < "%APP_ROOT%\active.txt"
set "APP_EXE=%APP_ROOT%\versions\%APP_VERSION%\chat-notepad.exe"
if not exist "%APP_EXE%" goto invalidInstall
"%APP_EXE%" %*
exit /b %ERRORLEVEL%

:notInstalled
echo Chat Notepad is not installed. Run install_portable.ps1 from an extracted package. 1>&2
exit /b 1

:invalidInstall
echo The active Chat Notepad package is missing. Reinstall a portable package. 1>&2
exit /b 1
