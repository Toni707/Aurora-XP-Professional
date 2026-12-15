Set f = CreateObject("Scripting.FileSystemObject")
Set w = CreateObject("WScript.Shell")
p = f.BuildPath(f.GetParentFolderName(WScript.ScriptFullName), "Disinstalla.ps1")
w.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File " & Chr(34) & p & Chr(34), 0, False
