@echo off
setlocal
set "PROJECT_ROOT=%~dp0"

where powershell.exe >nul 2>&1
if errorlevel 1 (
    echo ERRO: Windows PowerShell nao foi encontrado.
    exit /b 1
)

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%PROJECT_ROOT%scripts\setup.ps1"
set "RESULT=%ERRORLEVEL%"

if not "%RESULT%"=="0" (
    echo.
    echo A preparacao falhou. Leia a mensagem de erro acima.
)

exit /b %RESULT%
