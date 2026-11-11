"""Exporta el contrato sin conectarse a Azure. Ejecutar como módulo desde backend."""
import json
from pathlib import Path
from server import app

Path('openapi.json').write_text(json.dumps(app.openapi(), ensure_ascii=False, indent=2)+'\n', encoding='utf-8')
print('Contrato escrito en backend/openapi.json')
