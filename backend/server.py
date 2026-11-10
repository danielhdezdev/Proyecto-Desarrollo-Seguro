from fastapi import FastAPI

app = FastAPI(title="Expedientes clínicos")


@app.get("/")
def home():
    return {"message": "Servidor funcionando"}
