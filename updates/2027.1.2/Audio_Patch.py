"""Apply Aurora XP 2027.1.2 sound integration to the 2027.1.1 source tree."""
from pathlib import Path

AUDIO_CODE = '''
# XP-style sound events; recordings are user assets, not bundled.
import wave
try:
    import winsound
except ImportError:
    winsound = None
SOUNDS = ROOT / 'sounds'
SOUND_NAMES = {'startup':'Windows XP Startup.wav', 'shutdown':'Windows XP Shutdown.wav',
               'logon':'Windows XP Logon Sound.wav', 'logoff':'Windows XP Logoff Sound.wav'}

def sound_duration(path):
    if path.stat().st_size > 4*1024*1024:
        raise ValueError('File audio troppo grande')
    with wave.open(str(path), 'rb') as w:
        duration = w.getnframes()/w.getframerate()
        if not 0 < duration <= 20 or w.getcomptype() != 'NONE':
            raise ValueError('WAV PCM non valido')
        if len(w.readframes(w.getnframes())) != w.getnframes()*w.getnchannels()*w.getsampwidth():
            raise ValueError('WAV incompleto')
        return int(duration*1000)+150

def play_sound(event):
    path = SOUNDS / SOUND_NAMES[event]
    try:
        duration = sound_duration(path)
        if winsound is not None:
            winsound.PlaySound(str(path), winsound.SND_FILENAME | winsound.SND_ASYNC | winsound.SND_NODEFAULT)
            return duration
    except (OSError, ValueError, EOFError, wave.Error, RuntimeError):
        pass
    return 0

def import_xp_sounds(parent):
    import zipfile
    folder = QFileDialog.getExistingDirectory(parent, 'Cartella Media di Windows XP o cartella dei WAV')
    if not folder:
        return
    SOUNDS.mkdir(parents=True, exist_ok=True)
    count = 0
    try:
        found = {p.name.casefold():p for p in Path(folder).iterdir() if p.is_file()}
        for name in SOUND_NAMES.values():
            source = found.get(name.casefold())
            if source is not None:
                sound_duration(source)
                if source.resolve() != (SOUNDS/name).resolve():
                    shutil.copy2(source, SOUNDS/name)
                count += 1
        QMessageBox.information(parent, 'Suoni di sistema', f'Importati {count} suoni su 4. I file mancanti non verranno riprodotti.')
    except Exception as exc:
        QMessageBox.warning(parent, 'Suoni di sistema', str(exc))

'''

def apply(base):
    file = base/'aurora.py'
    source = file.read_text(encoding='utf-8-sig')
    def replace(old,new):
        nonlocal source
        if source.count(old)!=1:
            raise ValueError('Sorgente incompatibile: '+old[:80])
        source=source.replace(old,new,1)
    replace('def password_hash(', AUDIO_CODE+'\ndef password_hash(')
    replace("        self.user = ''\n", "        self.user = ''\n        self.first_login = True\n")
    replace('        self.user = n\n        self.show_desktop()', "        self.user = n\n        self.show_desktop()\n        play_sound('startup' if self.first_login else 'logon')\n        self.first_login = False")
    replace('        self.area.closeAllSubWindows()\n        self.show_login_screen()', "        self.area.closeAllSubWindows()\n        self.show_login_screen()\n        play_sound('logoff')")
    replace("        form.addRow('Edizione', QLabel(APP_NAME+' '+VERSION))", "        form.addRow('Edizione', QLabel(APP_NAME+' '+VERSION))\n        audio=QPushButton('Importa suoni originali XP'); audio.clicked.connect(lambda:import_xp_sounds(w)); form.addRow(audio)\n        test=QPushButton('Prova suono di avvio'); test.clicked.connect(lambda:play_sound('startup')); form.addRow(test)")
    replace('        QTimer.singleShot(2200,finish)', "        duration=play_sound('shutdown')\n        if choice[0]=='restart': self.first_login=True\n        QTimer.singleShot(max(2200,duration),finish)")
    updater=base/'aurora_update.py'
    u=updater.read_text(encoding='utf-8-sig')
    if "VERSION = '2027.1.1'" not in u: raise ValueError('Versione non compatibile')
    u=u.replace("VERSION = '2027.1.1'", "VERSION = '2027.1.2'",1)
    compile(source,str(file),'exec'); compile(u,str(updater),'exec')
    file.write_text(source,encoding='utf-8'); updater.write_text(u,encoding='utf-8')

if __name__=='__main__':
    apply(Path(__file__).resolve().parent)
    print('Aurora XP 2027.1.2: patch audio applicata')
