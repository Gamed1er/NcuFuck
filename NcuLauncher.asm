; =====================================================================
; NcuLauncher.asm — NcuFuck 的純文字選單介面（不用打 cmd 指令）
;
; 用法：雙擊 NcuLauncher.exe（要跟 NcuFuck.exe、ncu_build.bat 放同一個資料夾）
;   1) 編譯 .ncu 成 .exe          （等於 NcuFuck <檔案>）
;   2) 編譯並執行                 （編譯成功後馬上跑產生的 .exe）
;   3) 只產生 .asm                （-S）
;   4) 只印 token                 （--tokens）
;   0) 離開
; 檔案路徑可以直接把檔案拖進視窗（會貼上帶引號的路徑，程式會把引號去掉）。
;
; 做法：本身不編譯任何東西，只是用 CreateProcess 去呼叫 NcuFuck.exe，
;       跟 NcuFuck 的 RunBuild 呼叫 ncu_build.bat 是同一招。
; 畫面文字用英文：Windows 主控台預設不是 UTF-8，中文會變亂碼。
; =====================================================================

INCLUDE Irvine32.inc

main EQU start@0

; =====================================================================
; Irvine 的 SmallWin.inc 沒有宣告的 Win32 函式和結構（跟 NcuFuck.asm 一樣）
; =====================================================================
GetModuleFileNameA PROTO,           ; 取得「自己這個 exe」的完整路徑
    hModule:DWORD,                  ; 0 = 自己
    lpFilename:PTR BYTE,
    nSize:DWORD

STARTUP_INFO STRUCT                 ; CreateProcess 的啟動設定（全填 0 = 跟我一樣）
    cb              DWORD ?         ; 這個結構的大小
    lpReserved      DWORD ?
    lpDesktop       DWORD ?
    lpTitle         DWORD ?
    dwX             DWORD ?
    dwY             DWORD ?
    dwXSize         DWORD ?
    dwYSize         DWORD ?
    dwXCountChars   DWORD ?
    dwYCountChars   DWORD ?
    dwFillAttribute DWORD ?
    dwFlags         DWORD ?
    wShowWindow     WORD  ?
    cbReserved2     WORD  ?
    lpReserved2     DWORD ?
    hStdInput       DWORD ?
    hStdOutput      DWORD ?
    hStdError       DWORD ?
STARTUP_INFO ENDS

PROC_INFO STRUCT                    ; CreateProcess 回傳的新程序資訊
    hProcess    DWORD ?
    hThread     DWORD ?
    dwProcessId DWORD ?
    dwThreadId  DWORD ?
PROC_INFO ENDS

; bInheritHandles = 1：子程序用同一個主控台視窗（輸出、鍵盤輸入才會在這裡）
CreateProcessA PROTO, lpApplicationName:PTR BYTE, lpCommandLine:PTR BYTE,
    lpProcessAttributes:DWORD, lpThreadAttributes:DWORD, bInheritHandles:DWORD,
    dwCreationFlags:DWORD, lpEnvironment:DWORD, lpCurrentDirectory:PTR BYTE,
    lpStartupInfo:PTR STARTUP_INFO, lpProcessInformation:PTR PROC_INFO

WaitForSingleObject PROTO,
    hHandle:DWORD,
    dwMilliseconds:DWORD

GetExitCodeProcess PROTO,
    hProcess:DWORD,
    lpExitCode:PTR DWORD

INFINITE = 0FFFFFFFFh

ARG_SIZE = 260                      ; 路徑 buffer 大小

; ---------- 自己寫的函式 ----------
FindCompiler PROTO
AskSource    PROTO
CleanPath    PROTO
BuildOutFile PROTO
BuildCmd     PROTO
RunCmd       PROTO
AppendStr    PROTO

.data
msgMenu     BYTE "==============================================", 0Dh, 0Ah
            BYTE "   NcuFuck Launcher  (NCU language compiler)", 0Dh, 0Ah
            BYTE "==============================================", 0Dh, 0Ah
            BYTE " 1) Compile a .ncu file to .exe", 0Dh, 0Ah
            BYTE " 2) Compile and run", 0Dh, 0Ah
            BYTE " 3) Generate the .asm only        (-S)", 0Dh, 0Ah
            BYTE " 4) Show tokens                   (--tokens)", 0Dh, 0Ah
            BYTE " 0) Exit", 0Dh, 0Ah
            BYTE "----------------------------------------------", 0Dh, 0Ah
            BYTE "Select: ", 0
msgAsk      BYTE 0Dh, 0Ah, "Path of the .ncu file (you can drag the file into this window):", 0Dh, 0Ah
            BYTE "> ", 0
msgBad      BYTE "Please type 0, 1, 2, 3 or 4.", 0Dh, 0Ah, 0
msgRun      BYTE 0Dh, 0Ah, "Running: ", 0
msgLaunch   BYTE "Could not start the program. Is NcuFuck.exe in the same folder as NcuLauncher.exe?", 0Dh, 0Ah, 0
msgFailed   BYTE "NcuFuck reported an error (exit code ", 0
msgCloseP   BYTE ")", 0Dh, 0Ah, 0
msgStart    BYTE 0Dh, 0Ah, "---------- running the program ----------", 0Dh, 0Ah, 0
msgEnd      BYTE 0Dh, 0Ah, "---------- program exited, code ", 0
msgEndTail  BYTE " ----------", 0Dh, 0Ah, 0
nameComp    BYTE "NcuFuck.exe", 0
extExe      BYTE ".exe", 0
extAsm      BYTE ".asm", 0
strQ        BYTE '"', 0
strQSQ      BYTE '" "', 0
optOut      BYTE " -o ", 0
optAsm      BYTE " -S -o ", 0
optTokens   BYTE " --tokens ", 0

.data?
compPath    BYTE ARG_SIZE+16 DUP(?) ; NcuFuck.exe 的完整路徑
srcPath     BYTE ARG_SIZE DUP(?)    ; 使用者輸入的 .ncu 路徑
outFile     BYTE ARG_SIZE+16 DUP(?) ; 要產生的 .exe / .asm 路徑
cmdLine     BYTE 1100 DUP(?)        ; 給 CreateProcess 的命令列
inBuf       BYTE 8 DUP(?)           ; 選單輸入
choice      BYTE ?                  ; 選了 1~4 哪一項
startInfo   STARTUP_INFO <>         ; .data? 會被清成 0
procInfo    PROC_INFO <>
exitCode    DWORD ?

.code
; =====================================================================
main PROC
; 主流程：顯示選單 → 問檔名 → 組命令列 → 呼叫 NcuFuck.exe →（選 2 才）執行成品
; =====================================================================
    mov  startInfo.cb, SIZEOF STARTUP_INFO
    INVOKE FindCompiler         ; compPath = 同資料夾的 NcuFuck.exe

menu_loop:
    call Clrscr
    mov  edx, OFFSET msgMenu
    call WriteString
    mov  edx, OFFSET inBuf
    mov  ecx, 7                 ; 最多讀 7 個字元（buffer 有 8 bytes）
    call ReadString             ; EAX = 讀到幾個字元
    cmp  eax, 0
    je   menu_loop              ; 直接按 Enter：重畫選單
    mov  al, inBuf
    cmp  al, '0'
    je   quit
    cmp  al, '1'
    jb   bad_choice
    cmp  al, '4'
    ja   bad_choice
    mov  choice, al

    INVOKE AskSource            ; 問檔名，CF = 1 代表沒輸入
    jc   menu_loop
    INVOKE BuildCmd             ; 依 choice 組出 cmdLine（outFile 也在這裡算好）

    mov  edx, OFFSET msgRun     ; 先把要執行的命令印出來
    call WriteString
    mov  edx, OFFSET cmdLine
    call WriteString
    call Crlf
    call Crlf

    INVOKE RunCmd               ; 執行 NcuFuck.exe 並等它結束
    jc   pause_menu             ; 啟動失敗（訊息 RunCmd 已經印了）
    call Crlf
    cmp  exitCode, 0
    jne  show_failed
    cmp  choice, '2'            ; 只有「編譯並執行」才要繼續跑成品
    jne  pause_menu

    ; ---- 選項 2：cmdLine = "outFile"，再執行一次 ----
    mov  edi, OFFSET cmdLine
    mov  edx, OFFSET strQ
    call AppendStr
    mov  edx, OFFSET outFile
    call AppendStr
    mov  edx, OFFSET strQ
    call AppendStr
    mov  edx, OFFSET msgStart
    call WriteString
    INVOKE RunCmd
    jc   pause_menu
    mov  edx, OFFSET msgEnd
    call WriteString
    mov  eax, exitCode
    call WriteDec
    mov  edx, OFFSET msgEndTail
    call WriteString
    jmp  pause_menu

show_failed:
    mov  edx, OFFSET msgFailed
    call WriteString
    mov  eax, exitCode
    call WriteDec
    mov  edx, OFFSET msgCloseP
    call WriteString
    jmp  pause_menu

bad_choice:
    mov  edx, OFFSET msgBad
    call WriteString
pause_menu:
    call Crlf
    call WaitMsg                ; Irvine：印 "Press any key to continue..." 並等按鍵
    jmp  menu_loop

quit:
    INVOKE ExitProcess, 0
main ENDP

; =====================================================================
FindCompiler PROC USES eax edx edi
; compPath = 「NcuLauncher.exe 所在的資料夾」+ "NcuFuck.exe"
; 輸入：無　輸出：compPath　修改：無
; =====================================================================
    INVOKE GetModuleFileNameA, 0, ADDR compPath, ARG_SIZE  ; EAX = 路徑長度
    mov  edi, OFFSET compPath
    add  edi, eax               ; EDI = 路徑結尾
fc_back:                        ; 從結尾往回找 '\'
    cmp  edi, OFFSET compPath
    je   fc_got
    dec  edi
    cmp  BYTE PTR [edi], '\'
    jne  fc_back
    inc  edi                    ; EDI = 檔名開頭
fc_got:
    mov  edx, OFFSET nameComp   ; 把 "NcuLauncher.exe" 換成 "NcuFuck.exe"
    call AppendStr
    ret
FindCompiler ENDP

; =====================================================================
AskSource PROC USES eax ecx edx
; 問使用者 .ncu 的路徑，結果放 srcPath
; 輸出：CF = 1 代表沒有輸入（呼叫者回選單）；CF = 0 代表 srcPath 有東西
; =====================================================================
    mov  edx, OFFSET msgAsk
    call WriteString
    mov  edx, OFFSET srcPath
    mov  ecx, ARG_SIZE - 1
    call ReadString
    INVOKE CleanPath
    cmp  srcPath, 0             ; 第一個字元是 0 = 空字串
    je   as_empty
    clc
    ret
as_empty:
    stc
    ret
AskSource ENDP

; =====================================================================
CleanPath PROC USES eax esi edi
; 整理 srcPath：去掉所有雙引號、開頭的空白、結尾的空白
; （把檔案拖進視窗時，路徑會帶引號，結尾還可能多一個空白）
; =====================================================================
    mov  esi, OFFSET srcPath    ; ESI = 讀取位置
    mov  edi, esi               ; EDI = 寫入位置（永遠不會超過 ESI）
cp_next:
    mov  al, [esi]
    inc  esi
    cmp  al, 0
    je   cp_end
    cmp  al, '"'                ; 引號：跳過
    je   cp_next
    cmp  al, ' '
    jne  cp_copy
    cmp  edi, OFFSET srcPath    ; 還沒寫任何字元 = 開頭的空白：跳過
    je   cp_next
cp_copy:
    mov  [edi], al
    inc  edi
    jmp  cp_next
cp_end:
    mov  BYTE PTR [edi], 0
cp_trim:                        ; 結尾的空白往前清掉
    cmp  edi, OFFSET srcPath
    je   cp_done
    dec  edi
    cmp  BYTE PTR [edi], ' '
    jne  cp_done
    mov  BYTE PTR [edi], 0
    jmp  cp_trim
cp_done:
    ret
CleanPath ENDP

; =====================================================================
BuildOutFile PROC USES eax ebx ecx edx esi edi
; outFile = srcPath 把副檔名換成 EDX 指的字串（".exe" 或 ".asm"）
;   examples\hello.ncu + ".exe" → examples\hello.exe（放在原始檔旁邊）
; 輸入：EDX = 新副檔名　輸出：outFile　修改：無
; =====================================================================
    mov  esi, OFFSET srcPath
    mov  edi, OFFSET outFile
    xor  ebx, ebx               ; EBX = 最後一個 '.' 的位置（0 = 沒有）
    xor  ecx, ecx               ; ECX = 最後一個 '\' 或 '/' 的位置
bo_copy:
    mov  al, [esi]
    mov  [edi], al
    cmp  al, 0
    je   bo_copied
    cmp  al, '.'
    jne  bo_not_dot
    mov  ebx, edi
bo_not_dot:
    cmp  al, '\'
    je   bo_slash
    cmp  al, '/'
    jne  bo_next
bo_slash:
    mov  ecx, edi
bo_next:
    inc  esi
    inc  edi
    jmp  bo_copy
bo_copied:                      ; EDI 停在結尾的 0
    cmp  ebx, 0                 ; 沒有 '.'：直接在後面接副檔名
    je   bo_append
    cmp  ebx, ecx               ; '.' 在最後一個斜線前面（例如 a.b\hello）：不算副檔名
    jbe  bo_append
    mov  edi, ebx               ; 從 '.' 開始蓋掉舊副檔名
bo_append:
    call AppendStr              ; EDX = 新副檔名
    ret
BuildOutFile ENDP

; =====================================================================
BuildCmd PROC USES eax edx edi
; 依 choice 組出給 NcuFuck.exe 的命令列 cmdLine
;   1、2：  "NcuFuck.exe" -o "x.exe" "x.ncu"
;   3：     "NcuFuck.exe" -S -o "x.asm" "x.ncu"
;   4：     "NcuFuck.exe" --tokens "x.ncu"
; 路徑都加引號，資料夾名稱有空白也沒問題。
; =====================================================================
    mov  edi, OFFSET cmdLine
    mov  edx, OFFSET strQ       ; "<compPath>"
    call AppendStr
    mov  edx, OFFSET compPath
    call AppendStr
    mov  edx, OFFSET strQ
    call AppendStr

    cmp  choice, '4'
    je   bc_tokens
    cmp  choice, '3'
    je   bc_asm

    mov  edx, OFFSET extExe     ; 選項 1、2：產生 .exe
    call BuildOutFile
    mov  edx, OFFSET optOut     ; ` -o `
    call AppendStr
    jmp  bc_out

bc_asm:
    mov  edx, OFFSET extAsm     ; 選項 3：只產生 .asm
    call BuildOutFile
    mov  edx, OFFSET optAsm     ; ` -S -o `
    call AppendStr

bc_out:                         ; "<outFile>" "<srcPath>"
    mov  edx, OFFSET strQ
    call AppendStr
    mov  edx, OFFSET outFile
    call AppendStr
    mov  edx, OFFSET strQSQ
    call AppendStr
    jmp  bc_src

bc_tokens:
    mov  edx, OFFSET optTokens  ; ` --tokens `
    call AppendStr
    mov  edx, OFFSET strQ
    call AppendStr

bc_src:
    mov  edx, OFFSET srcPath
    call AppendStr
    mov  edx, OFFSET strQ
    call AppendStr
    ret
BuildCmd ENDP

; =====================================================================
RunCmd PROC
; 執行 cmdLine，等它結束，exit code 放 exitCode
; 輸出：CF = 1 代表程式根本啟動不了（已印訊息）；CF = 0 代表跑完了
; =====================================================================
    INVOKE CreateProcessA, 0, ADDR cmdLine, 0, 0, 1, 0, 0, 0,
           ADDR startInfo, ADDR procInfo
    test eax, eax               ; EAX = 0 代表失敗
    jz   rc_fail
    INVOKE WaitForSingleObject, procInfo.hProcess, INFINITE
    INVOKE GetExitCodeProcess, procInfo.hProcess, ADDR exitCode
    INVOKE CloseHandle, procInfo.hProcess
    INVOKE CloseHandle, procInfo.hThread
    clc
    ret
rc_fail:
    mov  edx, OFFSET msgLaunch
    call WriteString
    stc
    ret
RunCmd ENDP

; =====================================================================
AppendStr PROC USES eax edx
; 把 EDX 指的字串接到 EDI 後面，EDI 停在新的結尾 0
; 輸入：EDX = 來源字串，EDI = 目的地　修改：EDI
; =====================================================================
as_loop:
    mov  al, [edx]
    cmp  al, 0
    je   as_done
    mov  [edi], al
    inc  edx
    inc  edi
    jmp  as_loop
as_done:
    mov  BYTE PTR [edi], 0
    ret
AppendStr ENDP

END main
