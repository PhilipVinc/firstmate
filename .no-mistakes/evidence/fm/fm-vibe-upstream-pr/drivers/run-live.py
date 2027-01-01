import os, subprocess, sys
from pathlib import Path
root=Path.cwd(); ev=Path('~/.no-mistakes/evidence/01MB8DFVX6ZD0BD8XR6XXBH2BZ')
backend=sys.argv[1]
env=dict(os.environ,HOME=str(root/'.vibe-validation/native/home'),VIBE_HOME=str(root/'.vibe-validation/native/home'),TMPDIR=str(root/'.vibe-validation/tmp'),FM_VIBE_SIGNALS_LIVE='1',FM_VIBE_BACKEND=backend,FM_VIBE_MODEL='lab-model',FM_VIBE_EFFORT='low',EVIDENCE_DIR=str(ev),LAB_API_KEY='ambient-wrong',MISTRAL_API_KEY='ambient-wrong')
if backend=='rex':
 home=root/'.vibe-validation/rex-vibe-home'; home.mkdir(exist_ok=True); (home/'config.toml').write_text((root/'.vibe-validation/native/home/config.toml').read_text().replace('18791','18793')); (home/'.env').write_text('LAB_API_KEY=synthetic-dotenv\n'); env.update(HOME=str(home),VIBE_HOME=str(home),LAB_API_PORT='18793')
server=subprocess.Popen(['python3','.vibe-validation/api.py'],env=env)
try:
 driver=root/f'.vibe-validation/live-guard-{backend}.sh'; driver.write_text((root/'.vibe-validation/live-guard.sh').read_text())
 with (ev/f'{backend}-live.log').open('w') as f:
  p=subprocess.run(['bash',str(driver)],env=env,stdout=f,stderr=subprocess.STDOUT,timeout=300)
 print(backend,'exit',p.returncode)
 raise SystemExit(p.returncode)
finally:
 server.terminate(); server.wait(timeout=10)
