import os


# Las pruebas locales usan configuración ficticia.
# Las de integración conservan la configuración real de Azure.
if os.getenv("RUN_AZURE_INTEGRATION") != "1":
    os.environ.update({
        "ENTRA_TENANT_ID":
            "00000000-0000-0000-0000-000000000001",

        "ENTRA_API_CLIENT_ID":
            "00000000-0000-0000-0000-000000000002",

        "ENTRA_WEB_CLIENT_ID":
            "00000000-0000-0000-0000-000000000003",

        "ENTRA_API_SCOPE":
            "api://00000000-0000-0000-0000-000000000002/access_as_user",

        "ENTRA_GROUP_MEDICOS_ID":
            "00000000-0000-0000-0000-000000000010",

        "ENTRA_GROUP_RECEPCION_ID":
            "00000000-0000-0000-0000-000000000011",

        "ENTRA_GROUP_AUDITORES_ID":
            "00000000-0000-0000-0000-000000000012",

        "ENTRA_GROUP_ADMIN_APP_ID":
            "00000000-0000-0000-0000-000000000013",

        "AZURE_SQL_SERVER":
            "test-server.invalid",

        "AZURE_SQL_DATABASE":
            "test-database",
    })