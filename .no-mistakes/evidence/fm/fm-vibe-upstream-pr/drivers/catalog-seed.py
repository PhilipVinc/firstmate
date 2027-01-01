import importlib.util,asyncio
from vibe.app_server._model_catalog_service import ModelCatalogKey, ModelCatalogResponse, store_cached_model_catalog
s=importlib.util.spec_from_file_location('adapter','bin/fm-vibe-config.py'); a=importlib.util.module_from_spec(s);s.loader.exec_module(a)
async def seed():
 o,_=await a.startup_configuration(); key=await ModelCatalogKey.of(o.config,None); assert key is not None
 response=ModelCatalogResponse.model_validate({'models':[{'id':'mistral-5-0-flash','label':'Mistral 5 Flash','aliases':['mistral-5-flash'],'parameters':{'reasoning':['low','high','max']},'capabilities':{'completion_chat':True,'function_calling':True}}]})
 store_cached_model_catalog(key.disk_key,response)
 print('Seeded native catalog: mistral-5-flash -> mistral-5-0-flash; low/high/max')
asyncio.run(seed())
