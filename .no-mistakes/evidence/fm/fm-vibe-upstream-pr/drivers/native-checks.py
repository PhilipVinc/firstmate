import json,os,subprocess,shutil
from pathlib import Path
root=Path.cwd(); base=root/'.vibe-validation/checks'; home=base/'home'; worker=base/'project/nested'; shutil.rmtree(base,ignore_errors=True); home.mkdir(parents=True,exist_ok=True); worker.mkdir(parents=True,exist_ok=True)
vibe=shutil.which('vibe'); adapter=str(root/'bin/fm-vibe-config.py')
env={k:v for k,v in os.environ.items() if not k.upper().startswith('VIBE_')}; env.update(HOME=str(home),VIBE_HOME=str(home),MISTRAL_API_KEY='ambient-synthetic',CUSTOM_PROVIDER_API_KEY='ambient-synthetic')
settings='active_model="oracle-large"\nenable_update_checks=false\nenable_auto_approve=true\n[models.oracle-large]\nname="mistral-large-4"\nprovider="mistral"\nthinking_levels=["off","low","medium","high"]\n[models.oracle-flash]\nname="mistral-5-0-flash"\nprovider="mistral"\nthinking_levels=["low","high","max"]\n'
(home/'config.toml').write_text(settings); (home/'.env').write_text('MISTRAL_API_KEY=synthetic-dotenv\nCUSTOM_PROVIDER_API_KEY=synthetic-dotenv\n')
def run(label,*args,ok=True):
 p=subprocess.run(['python3',adapter,*map(str,args)],env=env,text=True,capture_output=True,timeout=35); print(label,'exit='+str(p.returncode),p.stdout.strip(),p.stderr.strip(),flush=True); assert (p.returncode==0)==ok,(label,p.stderr); return p.stdout.strip()
assert run('explicit model and low accepted',vibe,worker,'oracle-large','low')=='oracle-large'
assert run('model scoped off accepted',vibe,worker,'oracle-large','off')=='oracle-large'
run('Flash medium refused',vibe,worker,'oracle-flash','medium',ok=False)
run('Flash off refused',vibe,worker,'oracle-flash','off',ok=False)
run('unknown model refuses fallback',vibe,worker,'nonexistent-model','low',ok=False)
(home/'.env').write_text('MISTRAL_API_KEY=synthetic-dotenv\nVIBE_ALLOWED_MODELS=["*flash*"]\nCUSTOM_PROVIDER_API_KEY=synthetic-dotenv\n')
run('dotenv changes effort-only effective model before launch',vibe,worker,'default','medium',ok=False)
assert run('dotenv Flash low accepted',vibe,worker,'default','low')=='oracle-flash'
(home/'.env').write_text('MISTRAL_API_KEY=synthetic-dotenv\nCUSTOM_PROVIDER_API_KEY=synthetic-dotenv\n')
frags=home/'config.d'; frags.mkdir(); provider='[[providers]]\nname="custom"\napi_base="http://127.0.0.1:18791/v1"\n"api_key_env_var"="CUSTOM_PROVIDER_API_KEY"\n'
for encoding in ['utf-8-sig','utf-16']:
 (frags/'custom.toml').write_text(provider,encoding='utf-8'); (home/'config.toml').write_text(settings,encoding=encoding)
 conf=json.loads(run(encoding+' fragment snapshot', '--environment',vibe,'',worker)); assert 'CUSTOM_PROVIDER_API_KEY' in conf['unset']; assert 'ambient-synthetic' not in json.dumps(conf)
 allow=base/'allowlist'; allow.write_text('CUSTOM_PROVIDER_API_KEY\n'); run(encoding+' provider credential allowlist refused','--environment',vibe,allow,worker,ok=False)
(frags/'custom.toml').unlink()
(home/'cache.toml').write_text('[update_cache]\nlatest_version="3.2.9"\ndismissed_version="3.2.7"\n')
run('startup modal preflight refuses cached upgrade','--check-update-modal','3.2.4',ok=False)
(home/'cache.toml').write_text('[update_cache]\nlatest_version="3.2.9"\ndismissed_version="3.2.9"\n')
run('dismissed cached upgrade permits launch','--check-update-modal','3.2.4')
