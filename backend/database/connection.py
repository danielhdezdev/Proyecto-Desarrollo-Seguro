import os
import struct
import time
from contextlib import closing
from pathlib import Path

import pyodbc
from azure.identity import AzureCliCredential
from dotenv import load_dotenv

load_dotenv(Path(__file__).resolve().parents[1] / ".env")

SQL_COPT_SS_ACCESS_TOKEN = 1256

# Cierra realmente las conexiones para permitir la pausa por inactividad.
pyodbc.pooling = False


def get_connection():
    server = os.environ["AZURE_SQL_SERVER"]
    database = os.environ["AZURE_SQL_DATABASE"]

    credential = AzureCliCredential(
        tenant_id=os.environ["ENTRA_TENANT_ID"]
    )
    token = credential.get_token(
        "https://database.windows.net/.default"
    )

    token_bytes = token.token.encode("utf-16-le")
    token_struct = struct.pack("<I", len(token_bytes)) + token_bytes

    connection_string = (
        "DRIVER={ODBC Driver 18 for SQL Server};"
        f"SERVER=tcp:{server},1433;"
        f"DATABASE={database};"
        "Encrypt=yes;"
        "TrustServerCertificate=no;"
    )

    for attempt in range(4):
        connection = None
        try:
            connection = pyodbc.connect(
                connection_string,
                attrs_before={
                    SQL_COPT_SS_ACCESS_TOKEN: token_struct
                },
                timeout=30,
            )
            connection.timeout = 30
            with closing(connection.cursor()) as cursor:
                cursor.execute('SET LOCK_TIMEOUT 10000;')
            return connection
        except pyodbc.Error as exc:
            if connection is not None:
                connection.close()
            is_unavailable = "(40613)" in str(exc)

            if not is_unavailable or attempt == 3:
                raise

            time.sleep(10)


if __name__ == "__main__":
    with closing(get_connection()) as connection:
        with closing(connection.cursor()) as cursor:
            cursor.execute(
                "SELECT DB_NAME(), USER_NAME(), "
                "(SELECT COUNT(*) FROM dbo.patients)"
            )
            row = cursor.fetchone()

            print(f"Base de datos: {row[0]}")
            print(f"Usuario: {row[1]}")
            print(f"Pacientes registrados: {row[2]}")
