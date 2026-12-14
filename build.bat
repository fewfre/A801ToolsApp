@echo off
setlocal
:: Runs scripts/package.sh with Git Bash. Extra args are passed through (e.g. `build.bat package air`).
:: Looks for Git's bash explicitly, since a plain `bash` on PATH can be WSL's instead.
set "GIT_BASH=%ProgramFiles%\Git\bin\bash.exe"
if not exist "%GIT_BASH%" set "GIT_BASH=%LOCALAPPDATA%\Programs\Git\bin\bash.exe"
if not exist "%GIT_BASH%" (
	echo ERROR: Git Bash not found. Install Git for Windows, or run scripts/package.sh from a Git Bash window.
	if not "%PAUSE_ON_EXIT%"=="0" pause
	exit /b 1
)
:: Pause at the end so a double-clicked window stays open (the VS Code Package task turns this off)
if not defined PAUSE_ON_EXIT set PAUSE_ON_EXIT=1
"%GIT_BASH%" "%~dp0scripts/package.sh" %*
