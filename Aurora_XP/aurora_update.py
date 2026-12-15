"""Signed update channel for the installed Windows edition."""
import base64, datetime, hashlib, json, os, queue, shutil, subprocess, sys, tempfile, threading, urllib.request, urllib.parse, zipfile
from pathlib import Path, PurePosixPath
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey
from PySide6.QtCore import QTimer
from PySide6.QtWidgets import QApplication, QMessageBox, QDialog, QVBoxLayout, QLabel, QPushButton, QDateTimeEdit, QFileDialog
from PySide6.QtCore import QDateTime
VERSION = '2027.1.5'
LIMIT = 2 * 1024**3

def version(s):
    p = tuple(int(x) for x in s.split('.'))
    if len(p) != 3 or any(x<0 for x in p): raise ValueError('Versione non valida')
    return p

def fetch(url, limit):
    if urllib.parse.urlsplit(url).scheme != 'https': raise ValueError('HTTPS obbligatorio')
    with urllib.request.urlopen(url, timeout=30) as r:
        if urllib.parse.urlsplit(r.geturl()).scheme != 'https': raise ValueError('Reindirizzamento non sicuro')
        data = r.read(limit+1)
    if len(data)>limit: raise ValueError('File troppo grande')
    return data

def stage_update(config, base):
    cfg=json.loads(config.read_text(encoding='utf-8-sig'))
    envelope=json.loads(fetch(cfg['manifest'],65536))
    raw=base64.b64decode(envelope['manifest'],validate=True)
    Ed25519PublicKey.from_public_bytes(base64.b64decode(cfg['public_key'],validate=True)).verify(base64.b64decode(envelope['signature'],validate=True),raw)
    m=json.loads(raw)
    if m['product']!='AuroraXP' or m['platform']!='windows-x64': raise ValueError('Pacchetto incompatibile')
    if version(m['version'])<=version(VERSION): return None
    size=int(m['size'])
    if not 0<size<=LIMIT: raise ValueError('Dimensione non valida')
    if urllib.parse.urlsplit(m['url']).scheme!='https': raise ValueError('HTTPS obbligatorio')
    work=Path(tempfile.mkdtemp(prefix='AuroraUpdate-',dir=base))
    try:
        archive=work/'release.zip'; h=hashlib.sha256(); n=0
        with urllib.request.urlopen(m['url'],timeout=60) as r, archive.open('wb') as f:
            if urllib.parse.urlsplit(r.geturl()).scheme!='https': raise ValueError('Reindirizzamento non sicuro')
            while True:
                chunk=r.read(1024*1024)
                if not chunk: break
                n+=len(chunk)
                if n>size: raise ValueError('Dimensione inattesa')
                h.update(chunk); f.write(chunk)
        if n!=size or h.hexdigest()!=m['sha256']: raise ValueError('Integrita non verificata')
        dest=work/'Application'; dest.mkdir()
        with zipfile.ZipFile(archive) as z:
            seen=set(); total=0
            for info in z.infolist():
                p=PurePosixPath(info.filename)
                if p.is_absolute() or any(x in ('..','.') or ':' in x or '\\' in x or x.endswith((' ','.')) for x in p.parts) or not p.parts: raise ValueError('Percorso ZIP non valido')
                if (info.external_attr>>16)&0o170000==0o120000: raise ValueError('Collegamento non ammesso')
                key=str(p).casefold()
                if key in seen: raise ValueError('Percorso duplicato')
                seen.add(key); total+=info.file_size
                if total>4*LIMIT: raise ValueError('Archivio troppo grande')
                out=dest.joinpath(*p.parts)
                if info.is_dir(): out.mkdir(parents=True,exist_ok=True)
                else:
                    out.parent.mkdir(parents=True,exist_ok=True)
                    with z.open(info) as r,out.open('wb') as f: shutil.copyfileobj(r,f)
        if not (dest/'AuroraXP.exe').is_file(): raise ValueError('Eseguibile mancante')
        archive.unlink()
        return (m['version'],dest)
    except BaseException:
        shutil.rmtree(work,ignore_errors=True); raise

class Updates:
    def __init__(self,shell,root,app_dir):
        self.shell=shell; self.root=root; self.app_dir=app_dir
        self.base=Path(os.environ.get('LOCALAPPDATA',str(root)))/'AuroraXP'
        self.config=root/'update-channel.json'; self.results=queue.Queue(); self.pending=None; self.running=False; self.due=None; self.prompting=False
        self.installed=sys.platform=='win32' and getattr(sys,'frozen',False) and Path(sys.executable).resolve().parent== (self.base/'Application').resolve()
        self.poll=QTimer(shell); self.poll.timeout.connect(self.tick); self.poll.start(1000)
        self.check_timer=QTimer(shell); self.check_timer.timeout.connect(self.check); self.check_timer.start(3600000)
        QTimer.singleShot(20000,self.check)
    def configure(self):
        name,_=QFileDialog.getOpenFileName(self.shell,'Seleziona configurazione attendibile del canale','','JSON (*.json)')
        if not name:return
        try:
            cfg=json.loads(Path(name).read_text(encoding='utf-8-sig'))
            if urllib.parse.urlsplit(cfg['manifest']).scheme!='https':raise ValueError('HTTPS obbligatorio')
            Ed25519PublicKey.from_public_bytes(base64.b64decode(cfg['public_key'],validate=True))
            if QMessageBox.question(self.shell,'Canale aggiornamenti','Autorizzare questa chiave e questo server per le future installazioni automatiche?\n'+cfg['manifest'])!=QMessageBox.StandardButton.Yes:return
            self.config.write_text(json.dumps(cfg),encoding='utf-8'); self.check(True)
        except Exception as e: QMessageBox.warning(self.shell,'Aggiornamenti',str(e))
    def check(self,manual=False):
        if not self.installed or not self.config.exists():
            if manual:QMessageBox.information(self.shell,'Aggiornamenti','Serve l’EXE installato e un canale HTTPS configurato.')
            return
        if self.pending:
            if manual:self.offer()
            return
        if self.running:return
        self.running=True
        def worker():
            try:self.results.put((stage_update(self.config,self.base),None,manual))
            except Exception as e:self.results.put((None,str(e) or type(e).__name__,manual))
        threading.Thread(target=worker,daemon=True).start()
    def busy(self):
        area=getattr(self.shell,'area',None)
        return bool(area is not None and area.subWindowList()) or bool(getattr(self.shell,'active_downloads',0)) or QApplication.activeModalWidget() is not None
    def tick(self):
        try:
            result,error,manual=self.results.get_nowait(); self.running=False
            if error:
                with (self.root/'update.log').open('a',encoding='utf-8') as f:f.write(str(datetime.datetime.now())+' '+error+'\n')
                if manual:QMessageBox.warning(self.shell,'Aggiornamenti',error)
            elif result:
                self.pending=result; self.due=datetime.datetime.now()
            elif manual:QMessageBox.information(self.shell,'Aggiornamenti','Aurora è aggiornato.')
        except queue.Empty:pass
        if self.pending and self.due and datetime.datetime.now()>=self.due and not self.prompting:
            if QApplication.activeModalWidget() is not None:return
            if self.busy():self.offer()
            else:self.restart()
    def offer(self):
        if not self.pending or self.prompting:return
        self.prompting=True
        try:
            d=QDialog(self.shell); d.setWindowTitle('Aggiornamenti automatici'); v=QVBoxLayout(d)
            label=QLabel('Aggiornamento '+self.pending[0]+' pronto. Salvare i documenti prima del riavvio di Aurora.'); label.setWordWrap(True);v.addWidget(label)
            when=QDateTimeEdit(QDateTime.currentDateTime().addSecs(3600));when.setCalendarPopup(True);when.setMinimumDateTime(QDateTime.currentDateTime());when.setDisplayFormat('dd/MM/yyyy HH:mm');v.addWidget(when)
            now=QPushButton('Riavvia adesso');later=QPushButton('Riavvia più tardi all’orario scelto');v.addWidget(now);v.addWidget(later)
            now.clicked.connect(lambda:d.done(1));later.clicked.connect(lambda:d.done(2));r=d.exec()
            if r==1:
                if self.busy() and QMessageBox.question(self.shell,'Riavvio','Hai salvato il lavoro? Le finestre verranno chiuse.')!=QMessageBox.StandardButton.Yes:self.due=datetime.datetime.now()+datetime.timedelta(minutes=5)
                else:self.restart()
            else:self.due=max(datetime.datetime.now()+datetime.timedelta(minutes=1),when.dateTime().toPython()) if r==2 else datetime.datetime.now()+datetime.timedelta(hours=1)
        finally:self.prompting=False
    def restart(self):
        helper=self.app_dir/'Apply_Update.ps1'
        try:
            target=self.pending[1]; copied=target.parent/'Apply_Update.ps1';shutil.copy2(helper,copied)
            area=getattr(self.shell,'area',None)
            if area is not None:
                area.closeAllSubWindows()
                if area.subWindowList():
                    self.due=datetime.datetime.now()+datetime.timedelta(minutes=5);return
            ps=Path(os.environ['SystemRoot'])/'System32/WindowsPowerShell/v1.0/powershell.exe'
            subprocess.Popen([str(ps),'-NoProfile','-ExecutionPolicy','Bypass','-File',str(copied),'-ParentId',str(os.getpid()),'-Stage',str(target)],cwd=str(target.parent),creationflags=0x08000000)
        except Exception as e:
            self.due=datetime.datetime.now()+datetime.timedelta(hours=1);QMessageBox.warning(self.shell,'Aggiornamenti',str(e));return
        self.pending=None; self.poll.stop(); self.check_timer.stop(); self.shell.close(); QApplication.quit()
