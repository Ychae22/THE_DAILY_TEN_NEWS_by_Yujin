@echo off
title THE DAILY TEN - 오늘의 뉴스 수집
cd /d "%~dp0"

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\fetch_news.ps1"
echo.
echo 수집이 완료되었습니다. index.html 또는 실행하기.bat으로 확인하세요!
pause
