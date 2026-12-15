Set sh = CreateObject("WScript.Shell")
Set fs = CreateObject("Scripting.FileSystemObject")
base = fs.GetParentFolderName(WScript.ScriptFullName)
py = sh.ExpandEnvironmentStrings("%LOCALAPPDATA%") & "\AuroraXP\Python312\pythonw.exe"
pathFile = sh.ExpandEnvironmentStrings("%LOCALAPPDATA%") & "\AuroraXP\python-path.txt"
If fs.FileExists(pathFile) Then
 Set stream = fs.OpenTextFile(pathFile, 1, False, -1)
 If Not stream.AtEndOfStream Then py = fs.BuildPath(fs.GetParentFolderName(Trim(stream.ReadLine)), "pythonw.exe")
 stream.Close
End If
If Not fs.FileExists(py) Then
 MsgBox "Python non trovato. Eseguire prima l'installer.", 48, "Aurora XP"
Else
 sh.CurrentDirectory = base
 sh.Run Chr(34) & py & Chr(34) & " " & Chr(34) & base & "\aurora.py" & Chr(34), 1, False
End If
