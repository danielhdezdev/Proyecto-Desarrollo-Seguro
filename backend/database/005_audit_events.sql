CREATE TABLE dbo.audit_events (
    id BIGINT IDENTITY(1,1) NOT NULL,

    actor_object_id UNIQUEIDENTIFIER NULL,

    action NVARCHAR(64) NOT NULL,
    resource_type NVARCHAR(32) NOT NULL,
    resource_id UNIQUEIDENTIFIER NULL,

    outcome NVARCHAR(16) NOT NULL,

    created_at DATETIME2(0) NOT NULL
        CONSTRAINT DF_audit_events_created_at
        DEFAULT SYSUTCDATETIME(),

    CONSTRAINT PK_audit_events
        PRIMARY KEY (id),

    CONSTRAINT CK_audit_events_outcome
        CHECK (outcome IN ('success', 'denied', 'error'))
);

CREATE INDEX IX_audit_events_created_at
ON dbo.audit_events (
    created_at DESC,
    id DESC
);

GRANT SELECT, INSERT
ON OBJECT::dbo.audit_events
TO clinic_backend;