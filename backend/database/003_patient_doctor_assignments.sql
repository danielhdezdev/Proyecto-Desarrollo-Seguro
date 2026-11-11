CREATE TABLE dbo.patient_doctor_assignments (
    patient_id UNIQUEIDENTIFIER NOT NULL,
    doctor_object_id UNIQUEIDENTIFIER NOT NULL,
    assigned_by_object_id UNIQUEIDENTIFIER NOT NULL,

    assigned_at DATETIME2(0) NOT NULL
        CONSTRAINT DF_patient_doctor_assignments_assigned_at
        DEFAULT SYSUTCDATETIME(),

    CONSTRAINT PK_patient_doctor_assignments
        PRIMARY KEY (patient_id, doctor_object_id),

    CONSTRAINT FK_patient_doctor_assignments_patient
        FOREIGN KEY (patient_id)
        REFERENCES dbo.patients(id)
);

CREATE INDEX IX_patient_doctor_assignments_doctor
ON dbo.patient_doctor_assignments (
    doctor_object_id,
    patient_id
);

GRANT SELECT, INSERT
ON OBJECT::dbo.patient_doctor_assignments
TO clinic_backend;