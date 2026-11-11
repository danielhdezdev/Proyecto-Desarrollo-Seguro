-- Ejecutar como administrador Entra en clinica-db, después de 001 a 006.
-- Aditiva y repetible: conserva pacientes, citas, notas y auditoría existentes.
SET XACT_ABORT ON;
BEGIN TRANSACTION;

IF OBJECT_ID(N'dbo.app_users', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.app_users (
        object_id UNIQUEIDENTIFIER NOT NULL PRIMARY KEY,
        display_name NVARCHAR(200) NULL,
        is_active BIT NOT NULL CONSTRAINT DF_app_users_active DEFAULT 1,
        is_doctor BIT NOT NULL CONSTRAINT DF_app_users_doctor DEFAULT 0,
        tokens_valid_after DATETIME2(7) NOT NULL
            CONSTRAINT DF_app_users_valid_after DEFAULT '2000-01-01',
        last_seen_at DATETIME2(7) NOT NULL
            CONSTRAINT DF_app_users_seen DEFAULT SYSUTCDATETIME()
    );
END;

IF OBJECT_ID(N'dbo.clinical_note_corrections', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.clinical_note_corrections (
        id UNIQUEIDENTIFIER NOT NULL
            CONSTRAINT DF_note_corrections_id DEFAULT NEWID(),
        note_id UNIQUEIDENTIFIER NOT NULL,
        revision_number INT NOT NULL,
        author_object_id UNIQUEIDENTIFIER NOT NULL,
        content NVARCHAR(4000) NOT NULL,
        reason NVARCHAR(500) NOT NULL,
        created_at DATETIME2(7) NOT NULL
            CONSTRAINT DF_note_corrections_created DEFAULT SYSUTCDATETIME(),
        CONSTRAINT PK_note_corrections PRIMARY KEY (id),
        CONSTRAINT FK_note_corrections_note FOREIGN KEY (note_id)
            REFERENCES dbo.clinical_notes(id),
        CONSTRAINT UQ_note_corrections_revision UNIQUE (note_id, revision_number),
        CONSTRAINT CK_note_corrections_revision CHECK (revision_number > 0),
        CONSTRAINT CK_note_corrections_content
            CHECK (LEN(LTRIM(RTRIM(content))) > 0),
        CONSTRAINT CK_note_corrections_reason
            CHECK (LEN(LTRIM(RTRIM(reason))) > 0)
    );
END;

IF COL_LENGTH(N'dbo.audit_events', N'related_object_id') IS NULL
    ALTER TABLE dbo.audit_events ADD related_object_id UNIQUEIDENTIFIER NULL;

GRANT SELECT, INSERT, UPDATE ON OBJECT::dbo.app_users TO clinic_backend;
GRANT SELECT, INSERT ON OBJECT::dbo.clinical_note_corrections TO clinic_backend;
GRANT DELETE ON OBJECT::dbo.patient_doctor_assignments TO clinic_backend;
DENY UPDATE, DELETE ON OBJECT::dbo.clinical_notes TO clinic_backend;
DENY UPDATE, DELETE ON OBJECT::dbo.clinical_note_corrections TO clinic_backend;
DENY UPDATE, DELETE ON OBJECT::dbo.audit_events TO clinic_backend;
COMMIT TRANSACTION;
