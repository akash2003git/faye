' Faye hidden launcher shim: starts a PowerShell script with no console window.
Option Explicit

Function QuoteArg(ByVal value)
    QuoteArg = Chr(34) & Replace(value, Chr(34), "\" & Chr(34)) & Chr(34)
End Function

Dim args, i, scriptPath, extraArgs, shell, fso
Dim pathDirs, dirEntry, dirTrim, candidate, exePath, command

Set args = WScript.Arguments
If args.Count < 1 Then WScript.Quit 1

scriptPath = args(0)
Set shell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")

exePath = "powershell.exe"
pathDirs = Split(shell.ExpandEnvironmentStrings("%PATH%"), ";")
For Each dirEntry In pathDirs
    dirTrim = Replace(Trim(dirEntry), Chr(34), "")
    If Len(dirTrim) > 0 Then
        candidate = fso.BuildPath(dirTrim, "pwsh.exe")
        If fso.FileExists(candidate) Then
            exePath = candidate
            Exit For
        End If
    End If
Next

extraArgs = ""
For i = 1 To args.Count - 1
    extraArgs = extraArgs & " " & QuoteArg(args(i))
Next

command = QuoteArg(exePath) & " -NoProfile -STA -ExecutionPolicy Bypass -File " & QuoteArg(scriptPath) & extraArgs
shell.Run command, 0, False
WScript.Quit 0
