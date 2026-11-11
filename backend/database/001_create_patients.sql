CREATE TABLE dbo.patients (
    id UNIQUEIDENTIFIER NOT NULL
        CONSTRAINT DF_patients_id DEFAULT NEWID(),

    first_name NVARCHAR(100) NOT NULL,
    last_name NVARCHAR(150) NOT NULL,
    birth_date DATE NOT NULL,
    phone NVARCHAR(25) NULL,

    created_at DATETIME2(0) NOT NULL
        CONSTRAINT DF_patients_created_at
        DEFAULT SYSUTCDATETIME(),

    CONSTRAINT PK_patients PRIMARY KEY (id),

    CONSTRAINT CK_patients_first_name
        CHECK (LEN(LTRIM(RTRIM(first_name))) > 0),

    CONSTRAINT CK_patients_last_name
        CHECK (LEN(LTRIM(RTRIM(last_name))) > 0),

    CONSTRAINT CK_patients_birth_date
        CHECK (
            birth_date <= CONVERT(DATE, SYSUTCDATETIME())
        ),

    CONSTRAINT CK_patients_phone
        CHECK (
            phone IS NULL
            OR LEN(LTRIM(RTRIM(phone))) > 0
        )
);