USE CityCouncilServices;
GO

-- =====================================================================
--  CityCouncilServices — ОЧИЩЕННЯ ДАНИХ
--  Видаляє ВСІ рядки з усіх 10 таблиць. Структура (таблиці, поля, ключі,
--  індекси, обмеження) НЕ змінюється. Лічильники id скидаються до 1.
-- =====================================================================
SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRANSACTION;

DELETE FROM ApplicationHistory;
DELETE FROM Applications;
DELETE FROM TimeIntervals;
DELETE FROM Schedules;
DELETE FROM Citizens;
DELETE FROM Employees;
DELETE FROM Users;
DELETE FROM AdministrativeServices;
DELETE FROM ApplicationStatuses;
DELETE FROM Roles;

DBCC CHECKIDENT ('ApplicationHistory',     RESEED, 0) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('Applications',           RESEED, 0) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('TimeIntervals',          RESEED, 0) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('Schedules',              RESEED, 0) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('Citizens',               RESEED, 0) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('Employees',              RESEED, 0) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('Users',                  RESEED, 0) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('AdministrativeServices', RESEED, 0) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('ApplicationStatuses',    RESEED, 0) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('Roles',                  RESEED, 0) WITH NO_INFOMSGS;

COMMIT TRANSACTION;

SELECT N'Roles' AS [Таблиця], COUNT(*) AS [Рядків] FROM Roles
UNION ALL SELECT N'Users', COUNT(*) FROM Users
UNION ALL SELECT N'Employees', COUNT(*) FROM Employees
UNION ALL SELECT N'Citizens', COUNT(*) FROM Citizens
UNION ALL SELECT N'AdministrativeServices', COUNT(*) FROM AdministrativeServices
UNION ALL SELECT N'Schedules', COUNT(*) FROM Schedules
UNION ALL SELECT N'TimeIntervals', COUNT(*) FROM TimeIntervals
UNION ALL SELECT N'ApplicationStatuses', COUNT(*) FROM ApplicationStatuses
UNION ALL SELECT N'Applications', COUNT(*) FROM Applications
UNION ALL SELECT N'ApplicationHistory', COUNT(*) FROM ApplicationHistory;
