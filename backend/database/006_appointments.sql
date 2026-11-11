CREATE TABLE dbo.appointments (
    id UNIQUEIDENTIFIER NOT NULL
        CONSTRAINT DF_appointments_id DEFAULT NEWID(),

    patient_id UNIQUEIDENTIFIER NOT NULL,
    doctor_object_id UNIQUEIDENTIFIER NOT NULL,

    starts_at DATETIME2(0) NOT NULL,
    ends_at DATETIME2(0) NOT NULL,

    status NVARCHAR(16) NOT NULL
        CONSTRAINT DF_appointments_status
        DEFAULT N'scheduled',

    created_by_object_id UNIQUEIDENTIFIER NOT NULL,

    created_at DATETIME2(0) NOT NULL
        CONSTRAINT DF_appointments_created_at
        DEFAULT SYSUTCDATETIME(),

    CONSTRAINT PK_appointments
        PRIMARY KEY (id),

    CONSTRAINT FK_appointments_patient
        FOREIGN KEY (patient_id)
        REFERENCES dbo.patients(id),

    CONSTRAINT CK_appointments_dates
        CHECK (ends_at > starts_at),

    CONSTRAINT CK_appointments_status
        CHECK (status IN (N'scheduled', N'cancelled'))
);

CREATE INDEX IX_appointments_doctor_starts
ON dbo.appointments (
    doctor_object_id,
    starts_at
)
INCLUDE (ends_at, status);

CREATE INDEX IX_appointments_patient_starts
ON dbo.appointments (
    patient_id,
    starts_at
);

GRANT SELECT, INSERT, UPDATE
ON OBJECT::dbo.appointments
TO clinic_backend;