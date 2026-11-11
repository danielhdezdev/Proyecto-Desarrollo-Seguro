CREATE TABLE dbo.clinical_notes (
    id UNIQUEIDENTIFIER NOT NULL
        CONSTRAINT DF_clinical_notes_id DEFAULT NEWID(),

    patient_id UNIQUEIDENTIFIER NOT NULL,
    author_object_id UNIQUEIDENTIFIER NOT NULL,
    content NVARCHAR(4000) NOT NULL,

    created_at DATETIME2(0) NOT NULL
        CONSTRAINT DF_clinical_notes_created_at
        DEFAULT SYSUTCDATETIME(),

    CONSTRAINT PK_clinical_notes
        PRIMARY KEY (id),

    CONSTRAINT FK_clinical_notes_patient
        FOREIGN KEY (patient_id)
        REFERENCES dbo.patients(id),

    CONSTRAINT CK_clinical_notes_content
        CHECK (LEN(LTRIM(RTRIM(content))) > 0)
);

CREATE INDEX IX_clinical_notes_patient_created
ON dbo.clinical_notes (
    patient_id,
    created_at DESC,
    id
);

GRANT SELECT, INSERT
ON OBJECT::dbo.clinical_notes
TO clinic_backend;