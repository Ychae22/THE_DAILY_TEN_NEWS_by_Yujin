@echo off
title THE DAILY TEN NEWS by Yujin
cd /d "%~dp0"

echo ========================================================
echo   THE DAILY TEN NEWS by Yujin
echo ========================================================
echo.

for /f %%i in ('powershell -NoProfile -Command "Get-Date -Format yyyy-MM-dd"') do set TODAY=%%i

if exist "data\archive\%TODAY%.json" goto :READY

echo [1/2] 오늘(%TODAY%) 뉴스가 아직 없어 최신 뉴스를 수집합니다...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\fetch_news.ps1"
echo.
goto :START_SERVER

:READY
echo [1/2] 오늘(%TODAY%) 뉴스 브리핑이 준비되어 있습니다.
echo      (웹 화면 우측 상단 '새로 수집' 버튼으로 언제든 재수집 가능)
echo.

:START_SERVER
echo [2/2] 웹매거진 로컬 서버를 시작하고 브라우저를 엽니다...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\server.ps1"
pause
