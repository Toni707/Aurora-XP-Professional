"""Run on publisher's computer, never distribute the private key."""
import argparse,base64,hashlib,json,zipfile,urllib.parse
from pathlib import Path
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from cryptography.hazmat.primitives.serialization import Encoding,PrivateFormat,PublicFormat,NoEncryption
b64=lambda b:base64.b64encode(b).decode()
p=argparse.ArgumentParser();p.add_argument('version');p.add_argument('dist',type=Path);p.add_argument('https_base');p.add_argument('--key',type=Path,required=True);p.add_argument('--out',type=Path,default=Path('release'));a=p.parse_args()
if urllib.parse.urlsplit(a.https_base).scheme!='https':p.error('HTTPS obbligatorio')
if len(a.version.split('.'))!=3 or not all(x.isdecimal() for x in a.version.split('.')):p.error('versione numerica x.y.z')
if not (a.dist/'AuroraXP.exe').is_file():p.error('indicare dist/AuroraXP compilata su Windows')
if a.key.exists():key=Ed25519PrivateKey.from_private_bytes(a.key.read_bytes())
else:
 key=Ed25519PrivateKey.generate()
 with a.key.open('xb') as f:f.write(key.private_bytes(Encoding.Raw,PrivateFormat.Raw,NoEncryption()))
a.out.mkdir(exist_ok=True,parents=True)
name='AuroraXP-'+a.version+'.zip';archive=a.out/name
with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED) as z:
 for f in a.dist.rglob('*'):
  if f.is_file():z.write(f,f.relative_to(a.dist).as_posix())
h=hashlib.sha256()
with archive.open('rb') as f:
 for chunk in iter(lambda:f.read(1024*1024),b''):h.update(chunk)
base=a.https_base.rstrip('/')+'/'
m=json.dumps(dict(product='AuroraXP',platform='windows-x64',version=a.version,url=base+name,size=archive.stat().st_size,sha256=h.hexdigest()),separators=(',',':')).encode()
(a.out/'manifest.json').write_text(json.dumps(dict(manifest=b64(m),signature=b64(key.sign(m)))),encoding='utf-8')
(a.out/'update-channel.json').write_text(json.dumps(dict(manifest=base+'manifest.json',public_key=b64(key.public_key().public_bytes(Encoding.Raw,PublicFormat.Raw))),indent=2),encoding='utf-8')
print('Pubblicare ZIP e manifest.json via HTTPS; importare update-channel.json da fonte attendibile. Non pubblicare la chiave privata.')
