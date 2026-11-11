CREATE USER [backend.dev@danyawspruebasgmail.onmicrosoft.com]
FROM EXTERNAL PROVIDER;

CREATE ROLE clinic_backend;

GRANT SELECT, INSERT, UPDATE
ON OBJECT::dbo.patients
TO clinic_backend;

ALTER ROLE clinic_backend
ADD MEMBER [backend.dev@danyawspruebasgmail.onmicrosoft.com];