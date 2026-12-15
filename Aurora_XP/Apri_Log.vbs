Set sh = CreateObject("WScript.Shell")
p = sh.ExpandEnvironmentStrings("%LOCALAPPDATA%") & "\AuroraXP\installazione.log"
sh.Run "notepad.exe " & Chr(34) & p & Chr(34), 1, False
