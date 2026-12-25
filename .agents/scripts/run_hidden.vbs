Option Explicit

' Windowless launcher for QuestAgentQueue.
' Checks if a supported IDE (Antigravity / VS Code) is running before spawning pwsh.exe,
' so nothing executes and no console window ever flashes when IDEs are closed.
Dim fso, scriptDir, psScript, wmi, colProcs, shell, cmd
Set fso = CreateObject("Scripting.FileSystemObject")
scriptDir = fso.GetParentFolderName(WScript.ScriptFullName)
psScript = fso.BuildPath(scriptDir, "wake_ide_queue.ps1")

Set wmi = GetObject("winmgmts:\\.\root\cimv2")
Set colProcs = wmi.ExecQuery( _
    "SELECT Name FROM Win32_Process WHERE " & _
    "Name = 'Antigravity.exe' OR Name = 'Code.exe' OR Name = 'Code - Insiders.exe'" _
)

If colProcs.Count = 0 Then
    WScript.Quit 0
End If

Set shell = CreateObject("WScript.Shell")
cmd = "pwsh.exe -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File """ & psScript & """"
shell.Run cmd, 0, False
