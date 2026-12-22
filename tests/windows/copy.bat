@echo off
rem windows-check 自身のテスト用。日本語の表示・pause・ファイル作成を確かめる
echo カワウソの一覧を作ります
if "%~1"=="" exit /b 2
copy /y "%~1" "%~dpn1_out%~x1" >nul || exit /b 1
echo できました
pause
exit /b 0
