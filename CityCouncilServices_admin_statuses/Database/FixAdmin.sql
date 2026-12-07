USE CityCouncilServices;
GO
-- Створює або виправляє обліковий запис адміністратора: логін admin, пароль CityAdmin#2026.
-- Безпечно запускати повторно. Застосунок можна не зупиняти.
SET NOCOUNT ON;
DECLARE @role int = (SELECT id FROM Roles WHERE Name = N'Адміністратор');
IF @role IS NULL
BEGIN
    INSERT INTO Roles (Name, Description) VALUES (N'Адміністратор', N'Повне адміністрування');
    SET @role = SCOPE_IDENTITY();
END;

DECLARE @hash nvarchar(255) = N'AQAAAAIAAYagAAAAEA7rqfI3GfagZzSFj3kgJ8psZDI7BYt4OmOtrfYzssH04EwAT+Wu3d/d4h3YC2Xcow==';

IF EXISTS (SELECT 1 FROM Users WHERE Code_role = @role)
    UPDATE Users SET Login = N'admin', Password_hash = @hash
    WHERE id = (SELECT MIN(id) FROM Users WHERE Code_role = @role);
ELSE
    INSERT INTO Users (Login, Email, Password_hash, Code_role, Full_name, Date_of_birth, Passport_data, Tax_number, Phone, Address)
    VALUES (N'admin', N'city.council.admin@gmail.com', @hash, @role, N'Адміністратор системи', '1988-04-17',
            N'ID-картка № 004857213', N'3224958373', N'+380674512806', N'м. Вінниця, вул. Соборна, 59');

SELECT u.id, u.Login, u.Email, r.Name AS [Роль] FROM Users u JOIN Roles r ON r.id = u.Code_role WHERE r.Name = N'Адміністратор';
