import os, subprocess, json
from pathlib import Path
root=Path.cwd(); env=dict(os.environ, HOME=str(root/'.vibe-validation/native/home'), VIBE_HOME=str(root/'.vibe-validation/native/home'), MISTRAL_API_KEY='wrong-ambient', LAB_API_KEY='wrong-ambient')
server=subprocess.Popen(['python3','.vibe-validation/api.py'])
try:
 conf=subprocess.check_output(['python3','bin/fm-vibe-config.py','--environment',subprocess.check_output(['which','vibe'],text=True).strip(),'',str(root/'.vibe-validation/native/worker')],env=env,text=True).strip()
 p=subprocess.run(['python3',str(root/'bin/fm-vibe-config.py'),'--launch',conf,str(root/'.vibe-validation/native/sessions'),subprocess.check_output(['which','vibe'],text=True).strip(),'--trust','--auto-approve','--model','lab-model','--thinking','low','-p','Reply VIBE_GUARD_READY','--output','json'],cwd=root/'.vibe-validation/native/worker',env=env,text=True,capture_output=True,timeout=60)
 print('exit',p.returncode); print(p.stdout); print(p.stderr); print('snapshot',conf)
 if p.returncode: raise SystemExit(p.returncode)
finally:
 server.terminate(); server.wait(timeout=10)
