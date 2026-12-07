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


GO

-- =====================================================================
--  CityCouncilServices — НАПОВНЕННЯ БАЗИ ДАНИХ
--  Запускати після очищення (01_ClearData.sql) на ПОРОЖНІЙ базі.
--  • Облікового запису АДМІНІСТРАТОРА тут немає: застосунок сам створює
--    його при першому запуску (логін/пароль — у appsettings.json, SeedAdmin).
--  • Усі дати (розклад, записи, історія) обчислюються відносно поточної
--    дати й часу сервера, тому дані завжди «свіжі».
--  • Паролі збережено у вигляді хешів ASP.NET Core PasswordHasher (V3).
-- =====================================================================
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF EXISTS (SELECT 1 FROM Users) OR EXISTS (SELECT 1 FROM Roles)
BEGIN
    RAISERROR(N'База не порожня. Спочатку виконайте 01_ClearData.sql.', 16, 1);
    RETURN;
END;

BEGIN TRY
BEGIN TRANSACTION;

DECLARE @Now   datetime2(0) = SYSDATETIME();
DECLARE @Today date         = CAST(@Now AS date);
DECLARE @NowT  time(0)      = CAST(@Now AS time(0));

-- ---------- 1. Довідники: ролі, статуси заявок, адміністративні послуги ----------

INSERT INTO Roles (Name, Description) VALUES
(N'Громадянин', N'Перегляд послуг та власні заявки'),
(N'Працівник', N'Опрацювання заявок'),
(N'Адміністратор', N'Повне адміністрування');

INSERT INTO ApplicationStatuses (Name, Description) VALUES
(N'Нова', N'Заявку зареєстровано, очікує опрацювання.'),
(N'В обробці', N'Працівник опрацьовує заявку.'),
(N'Виконана', N'Адміністративну послугу надано.'),
(N'Відхилена', N'Заявку відхилено.'),
(N'Скасована', N'Запис скасовано громадянином або адміністратором.'),
(N'Потребує повторного запису', N'Не знайдено вільного працівника на той самий час.');

INSERT INTO AdministrativeServices (Name, Description, Requirements, Is_active) VALUES
(N'Реєстрація місця проживання', N'Реєстрація місця проживання фізичної особи.', N'Заява та документ, що посвідчує особу.', 1),
(N'Видача витягу з реєстру територіальної громади', N'Формування та видача витягу з реєстру територіальної громади.', N'Документ, що посвідчує особу.', 1),
(N'Видача довідки про склад сім’ї', N'Надання довідки з відомостями про склад сім’ї.', N'Документ, що посвідчує особу.', 1),
(N'Реєстрація місця перебування', N'Внесення відомостей про місце перебування особи.', N'Заява та документ, що посвідчує особу.', 1),
(N'Зняття з реєстрації місця проживання', N'Зняття особи з реєстрації місця проживання.', N'Заява та документ, що посвідчує особу.', 1),
(N'Державна реєстрація права власності на нерухоме майно', N'Реєстрація права власності на об’єкт нерухомості.', N'Документ про право власності та заява.', 1),
(N'Видача витягу з Державного реєстру речових прав на нерухоме майно', N'Надання інформації з реєстру речових прав.', N'Заява та документ, що посвідчує особу.', 1),
(N'Державна реєстрація обтяжень речових прав на нерухоме майно', N'Реєстрація обтяжень речових прав на нерухомість.', N'Документи, що підтверджують підставу обтяження.', 1),
(N'Виправлення помилок у Державному реєстрі речових прав', N'Внесення виправлень до відомостей реєстру речових прав.', N'Заява та документи, що підтверджують правильні відомості.', 1),
(N'Оформлення житлової субсидії', N'Прийом документів для призначення житлової субсидії.', N'Заява та декларація про доходи і витрати.', 1),
(N'Призначення державної соціальної допомоги малозабезпеченим сім’ям', N'Прийом заяви на державну соціальну допомогу.', N'Заява, декларація про доходи та документи членів сім’ї.', 1),
(N'Призначення допомоги при народженні дитини', N'Оформлення державної допомоги при народженні дитини.', N'Заява та свідоцтво про народження дитини.', 1),
(N'Видача посвідчення батькам багатодітної сім’ї', N'Оформлення посвідчення батькам багатодітної сім’ї.', N'Заява, свідоцтва про народження дітей та фотокартки.', 1),
(N'Державна реєстрація створення юридичної особи', N'Реєстрація створення юридичної особи.', N'Заява та рішення засновників.', 1),
(N'Державна реєстрація фізичної особи-підприємця', N'Реєстрація фізичної особи як підприємця.', N'Заява та документ, що посвідчує особу.', 1),
(N'Державна реєстрація змін до відомостей про юридичну особу', N'Внесення змін до відомостей про юридичну особу.', N'Заява та рішення уповноваженого органу юридичної особи.', 1),
(N'Державна реєстрація змін до відомостей про ФОП', N'Внесення змін до відомостей про фізичну особу-підприємця.', N'Заява та документ, що посвідчує особу.', 1),
(N'Державна реєстрація припинення підприємницької діяльності ФОП', N'Реєстрація припинення підприємницької діяльності ФОП.', N'Заява про державну реєстрацію припинення діяльності.', 1),
(N'Оформлення паспорта громадянина України для виїзду за кордон', N'Прийом документів для оформлення закордонного паспорта.', N'Паспорт громадянина України та інші документи відповідно до вимог послуги.', 1),
(N'Оформлення паспорта громадянина України у формі ID-картки', N'Прийом документів для оформлення паспорта у формі ID-картки.', N'Документи відповідно до підстави оформлення паспорта.', 1);


-- ---------- 2. Користувачі: 13 працівників і 66 громадян (адміністратора немає) ----------

DECLARE @RoleEmployee int = (SELECT id FROM Roles WHERE Name = N'Працівник');
DECLARE @RoleCitizen  int = (SELECT id FROM Roles WHERE Name = N'Громадянин');

INSERT INTO Users (Login, Email, Password_hash, Code_role, Full_name, Date_of_birth, Passport_data, Tax_number, Phone, Address) VALUES
(N'n.tymoshenko82', N'tymoshenkon83@gmail.com', N'AQAAAAIAAYagAAAAEElJoNCytB8ggr3SM5mQR/0G/BPbLU801n2JvrL5WStlkQdcSQc3323nRCY9fOVuXA==', @RoleEmployee, N'Тимошенко Наталія Юріївна', '1983-05-03', N'ID-картка № 003893922', N'3043826423', N'+380985517604', N'м. Вінниця, вул. Лермонтова, 113, кв. 5'),
(N'nazarenko.a72', N'alla_nazarenko1972@gmail.com', N'AQAAAAIAAYagAAAAEBxDBSSJxZTYeP6ExG5j+gPT5YB7IrObcbfzKSKN3sxUMh/wC/Gm8Zf349cUJG8S5Q==', @RoleEmployee, N'Назаренко Алла Андріївна', '1972-01-19', N'Паспорт МЕ № 374699', N'2631661160', N'+380952843142', N'м. Вінниця, вул. Польова, 77, кв. 21'),
(N'y.humeniuk', N'yurii.humeniuk63@gmail.com', N'AQAAAAIAAYagAAAAEAKRuwljUBs2SNaXlyh012phGUIiGGq6lvdlF/dOVud2grJOf+EkiA3UnMDln4HHqw==', @RoleEmployee, N'Гуменюк Юрій Анатолійович', '1998-02-19', N'Паспорт НК № 617225', N'3584423679', N'+380633681712', N'м. Вінниця, вул. Максимовича, 77, кв. 22'),
(N'dmytro.pavlenko', N'd.pavlenko@gmail.com', N'AQAAAAIAAYagAAAAEKKJKcWNcpoiFpFn27X8xaTL0fH0GCLSZtuSrlh0ZODBEkVHSCAKVUTE9pqYpsMe9w==', @RoleEmployee, N'Павленко Дмитро Леонідович', '1979-12-07', N'Паспорт СР № 233112', N'2919553557', N'+380639946011', N'м. Вінниця, вул. Козяківська, 101, кв. 55'),
(N'imyroshnychenko', N'myroshnychenkoi@gmail.com', N'AQAAAAIAAYagAAAAEAxkaloTaF0zPGS/c6kWFeoXx03B9AgcqNxUFg1MI6oFY3nFDk/mPNfRUvPZTJ0LTg==', @RoleEmployee, N'Мирошниченко Іван Петрович', '1985-12-20', N'Паспорт АК № 912289', N'3140070292', N'+380509457472', N'м. Вінниця, вул. Лесі Українки, 126'),
(N'mhavryliuk', N'm.havryliuk@gmail.com', N'AQAAAAIAAYagAAAAELJESRur7jFnxO/A4kzXXGhv5m1yHxa942dkamy5BBEf6d3tEwe9NFNZUXadP6prkA==', @RoleEmployee, N'Гаврилюк Марія Леонідівна', '1999-03-06', N'ID-картка № 003299211', N'3622449809', N'+380951786242', N'м. Вінниця, вул. Київська, 126, кв. 78'),
(N'v.ovcharenko38', N'viktor.ovcharenko41@gmail.com', N'AQAAAAIAAYagAAAAECrISmUMKDbTghN8Mpkm+8F4lQVVy+L4edt0JsLjcTzaCwFNYTUxjYV/+wPZSDRwdQ==', @RoleEmployee, N'Овчаренко Віктор Іванович', '1980-07-10', N'ID-картка № 003057209', N'2941114730', N'+380975927079', N'м. Вінниця, вул. Академіка Заболотного, 49'),
(N'yaroshenko.i70', N'inna.yaroshenko70@gmail.com', N'AQAAAAIAAYagAAAAECN8rHdg+6VnZltR8uYw/QshFBvL0unMvjEI4kYZy1BuhhTzl2UsZxgIZ/ua0PQhaw==', @RoleEmployee, N'Ярошенко Інна Анатоліївна', '1970-07-03', N'ID-картка № 002564220', N'2575170080', N'+380988927167', N'м. Вінниця, вул. Лермонтова, 130, кв. 66'),
(N'plevytskyi', N'pavlolevytskyi@gmail.com', N'AQAAAAIAAYagAAAAENhNbSOkXNj/9lUjc8pCvdtrQSyRR6QN8IEmnFQGmm3HZyebLxlwZKY9cwcjrluspw==', @RoleEmployee, N'Левицький Павло Павлович', '1977-11-16', N'Паспорт АМ № 342272', N'2844434274', N'+380933973272', N'м. Вінниця, вул. Польова, 7, кв. 69'),
(N'kklymenko70', N'klymenkok@gmail.com', N'AQAAAAIAAYagAAAAEIjPHfTt68eDs4OjrAQqyyHZ6Pm6oU2RqZcBe5+8XV3olLzoIogElKmZwxzn2tkx3w==', @RoleEmployee, N'Клименко Костянтин Олексійович', '1985-03-15', N'Паспорт СК № 578868', N'3112023535', N'+380637840221', N'м. Вінниця, вул. Лермонтова, 121, кв. 77'),
(N'alla.boiko10', N'boikoa@gmail.com', N'AQAAAAIAAYagAAAAEF4BPKMy3pRfH32zYgWJUC/btyJH+WMLYoxUEwUFcgUKTsG1VP7/vOdIQsjqZuv/FQ==', @RoleEmployee, N'Бойко Алла Євгенівна', '1978-06-08', N'ID-картка № 001295144', N'2864892201', N'+380929094092', N'м. Вінниця, вул. Лесі Українки, 127'),
(N'lhavryliuk84', N'liudmyla_havryliuk84@gmail.com', N'AQAAAAIAAYagAAAAELKNZfsb/LBRfHS0Y3CMcZqXk09ikG83H0P9r9kun0ETFTxZopehyW3msfPtQ4NVzA==', @RoleEmployee, N'Гаврилюк Людмила Богданівна', '1984-03-11', N'Паспорт СО № 722916', N'3075125460', N'+380915563790', N'м. Вінниця, вул. Київська, 17, кв. 1'),
(N'shvets.y', N'shvetsy@gmail.com', N'AQAAAAIAAYagAAAAEMJk769YaGYjRSkZlyzFkNkJlLRXSE/a9vI7+/fsX4xMSp/AOKRwaH6BNtKxpTz0XQ==', @RoleEmployee, N'Швець Євген Дмитрович', '1979-06-13', N'Паспорт АК № 839270', N'2901852570', N'+380738094065', N'м. Вінниця, вул. Брацлавська, 51, кв. 5');

INSERT INTO Users (Login, Email, Password_hash, Code_role, Full_name, Date_of_birth, Passport_data, Tax_number, Phone, Address) VALUES
(N'yana.klymenko25', N'klymenko.y85@gmail.com', N'AQAAAAIAAYagAAAAEKNUtu6iYqJBHDckrBl3wcdl/uSyWpeMDe84Ymqk/YyvJgbpudL3/S438DdWKpwZbw==', @RoleCitizen, N'Клименко Яна Іванівна', '1985-06-11', N'ID-картка № 002478244', N'3120831140', N'+380993389168', N'м. Вінниця, вул. Соборна, 68, кв. 1'),
(N'apavlenko', N'alla_pavlenko59@gmail.com', N'AQAAAAIAAYagAAAAEH1gTYNTuPYog7uMkuyznmX4mm0AXfuZ+SAIXBEi/+jQDqg0/wTxCWCQGnaLa1pobg==', @RoleCitizen, N'Павленко Алла Андріївна', '1959-04-16', N'Паспорт СН № 846629', N'2165516023', N'+380678925701', N'м. Вінниця, вул. Коцюбинського, 62, кв. 28'),
(N'zinchenko.p', N'petro_zinchenko95@gmail.com', N'AQAAAAIAAYagAAAAEJWqpPBR4p5q5QxoBNyoQSN6KZOP8qjBll4NNu+0ytqLCOObap6w79Py54VbJ7XUbA==', @RoleCitizen, N'Зінченко Петро Михайлович', '2003-11-10', N'ID-картка № 002468852', N'3793432719', N'+380931150084', N'м. Вінниця, вул. Соборна, 120, кв. 86'),
(N'istupak', N'i.stupak@gmail.com', N'AQAAAAIAAYagAAAAEPtCcQbng7dRN2oalosUzQBQmukdl2aIcJdl0p/3AuLytvx2FOTyFNuJrTxoz5zErA==', @RoleCitizen, N'Ступак Ігор Ярославович', '1990-03-07', N'ID-картка № 001394364', N'3293888911', N'+380979643503', N'м. Вінниця, вул. Некрасова, 38, кв. 29'),
(N'a.bilous57', N'a.bilous@gmail.com', N'AQAAAAIAAYagAAAAEPchZEG0xak2ay4W46Lfkkikpsm2Y6dLSoerK/nHpI98dpPqURS3LujKFxRT9Xq/Pw==', @RoleCitizen, N'Білоус Аліна Володимирівна', '1967-01-02', N'Паспорт АВ № 674780', N'2447308320', N'+380673844559', N'м. Вінниця, вул. Максимовича, 128, кв. 57'),
(N'l.humeniuk', N'liliia_humeniuk89@gmail.com', N'AQAAAAIAAYagAAAAENXxgW6ds5SA8ItnKAFLpEL+BAjqmYe9ESdyAJu/xLarR29mtJOyQvtFcvJHiBBT4A==', @RoleCitizen, N'Гуменюк Лілія Іванівна', '1989-01-04', N'Паспорт СЕ № 408907', N'3251198341', N'+380993258383', N'м. Вінниця, вул. Ляхова, 16, кв. 68'),
(N'larysa.tkachenko', N'larysa_tkachenko80@gmail.com', N'AQAAAAIAAYagAAAAEE3cevxiyKPL9OC+Kk2VKm3RSsnva3YNGjgeB3cgQ0zrLFBN/+O/7T2rd7t6RtuJCA==', @RoleCitizen, N'Ткаченко Лариса Денисівна', '1980-06-16', N'ID-картка № 001423167', N'2938723605', N'+380919114504', N'м. Вінниця, вул. Привокзальна, 116, кв. 28'),
(N'zinchenko.r', N'r.zinchenko59@gmail.com', N'AQAAAAIAAYagAAAAENpzLjdW01d07LkEcuQb+5TwK09DzEQfyhb7o2+YgQUc97tXee5Ph3OnrpGbQL26cg==', @RoleCitizen, N'Зінченко Роман Сергійович', '1959-01-06', N'ID-картка № 002571856', N'2155548870', N'+380664378206', N'м. Вінниця, вул. Лермонтова, 38, кв. 18'),
(N'a.levyka', N'a.levyka@gmail.com', N'AQAAAAIAAYagAAAAEHc9IpjgNUaNaED5/k6bUdkO3MMtXwjV3gYtdKW2xXtAk5IuIXcoWdmQMDxGUH+HfA==', @RoleCitizen, N'Левиька Алла Петрівна', '1995-08-09', N'ID-картка № 001628747', N'3491912909', N'+380966117411', N'м. Вінниця, просп. Космонавтів, 10, кв. 95'),
(N'viktor.rybak', N'rybakv@gmail.com', N'AQAAAAIAAYagAAAAEAsrqsyK6AgboKn+SMgi1gEXHWKpXMWR/BcxVbTI2XvwQagGsEciOv0RPhCwORDHxQ==', @RoleCitizen, N'Рибак Віктор Костянтинович', '1974-02-02', N'ID-картка № 003813855', N'2706162454', N'+380636756475', N'м. Вінниця, Хмельницьке шосе, 100, кв. 27'),
(N'martyniuk.z', N'zinaidamartyniuk2006@gmail.com', N'AQAAAAIAAYagAAAAEAaF5G/HTJS5WAKUeEzjyOI3UyK3fVWVQ6+VLKhSnnygrCoJtNW3xvE/AlGNHwXUQw==', @RoleCitizen, N'Мартинюк Зінаїда Максимівна', '2006-11-15', N'ID-картка № 001278942', N'3903565665', N'+380991740745', N'м. Вінниця, вул. Чехова, 133, кв. 63'),
(N'larysa.shaporenko', N'shaporenkol72@gmail.com', N'AQAAAAIAAYagAAAAEJnM2U8ZKzRH3JmzV2h0tCX/B/vvNStlXQq3sdGutKD1cxODPHHss8DTbm9gpDXn6g==', @RoleCitizen, N'Шапоренко Лариса Василівна', '1972-02-16', N'Паспорт ХК № 403587', N'2634498402', N'+380944192153', N'м. Вінниця, вул. Польова, 58, кв. 46'),
(N'nmelnyk', N'nadiia.melnyk63@gmail.com', N'AQAAAAIAAYagAAAAEOOO6Y8UB7uWbcTDcq+BBSbfXDlyUa+JoiuIOXbOhBBc8gQZGqRVVsDvX4x9t/y8Dg==', @RoleCitizen, N'Мельник Надія Євгенівна', '1963-09-27', N'ID-картка № 003762297', N'2328026322', N'+380935749995', N'м. Вінниця, вул. Козяківська, 114, кв. 4'),
(N'alina.yurchenko74', N'alinayurchenko74@gmail.com', N'AQAAAAIAAYagAAAAEANzsNL9olDKtGH5Evg+YpMKrxwKvgxsxvicUVS3rqCTCjvfPTlBoUtUpJUPIS9EkQ==', @RoleCitizen, N'Юрченко Аліна Богданівна', '1974-11-04', N'ID-картка № 003125748', N'2733669807', N'+380503042541', N'м. Вінниця, вул. Гагаріна, 140'),
(N'mchumak84', N'chumak.m64@gmail.com', N'AQAAAAIAAYagAAAAEP6wnX4Vr/f+HsNtcEFJg7YDzEv7eggCALZ5uhPmCwbq/cq95fVbbsWJtL4v+LwOhA==', @RoleCitizen, N'Чумак Маргарита Євгенівна', '1964-08-02', N'ID-картка № 001490774', N'2359072144', N'+380501056362', N'м. Вінниця, вул. Ляхова, 57'),
(N'stelmakh.t', N'stelmakht@gmail.com', N'AQAAAAIAAYagAAAAELatzyqavRIZezJvPacclqvb/X91FWkxnzP9wH/CyW7lxhpxKKckjR5YCeyxTCo0qQ==', @RoleCitizen, N'Стельмах Тарас Григорович', '1991-07-22', N'Паспорт ВН № 315969', N'3344087832', N'+380669047570', N'м. Вінниця, вул. Лермонтова, 40'),
(N'tkachenko.h', N'hryhoriitkachenko72@gmail.com', N'AQAAAAIAAYagAAAAEDOK48rk7bdLGSFlMHLfry0p+aMRqMhcE6zix26y3qOOR4CQM3+Kpr3lnmE100Sx9w==', @RoleCitizen, N'Ткаченко Григорій Степанович', '1972-12-12', N'ID-картка № 002100660', N'2664442158', N'+380988394398', N'м. Вінниця, вул. Привокзальна, 16, кв. 35'),
(N'o.borysenko', N'borysenko.o@gmail.com', N'AQAAAAIAAYagAAAAEM0RTyRGOLQpYEtm6Lxd6MapYpu56mAszcO2NJe52zcYBNIduvO3Mzbu479BIhxe8g==', @RoleCitizen, N'Борисенко Оксана Юріївна', '1987-04-15', N'ID-картка № 001895285', N'3188152043', N'+380671075182', N'м. Вінниця, вул. Незалежності, 11А, кв. 65'),
(N'p.hrytsenko', N'petrohrytsenko@gmail.com', N'AQAAAAIAAYagAAAAEF98Odw7x5heBL7rMjJKFDAYjkGzKSS28XBmeU2N6pbpXrcrQot+ss3h55PvwxHBjA==', @RoleCitizen, N'Гриценко Петро Михайлович', '2000-11-25', N'ID-картка № 003040603', N'3685417450', N'+380508198777', N'м. Вінниця, вул. Некрасова, 16, кв. 50'),
(N'rkovalenko1', N'roman_kovalenko1975@gmail.com', N'AQAAAAIAAYagAAAAEPYg3wqHUPcM7nBJNnHhEVrDiG9SeZMbKwdmG/GVcDlpHYR4qGcilKipx9IIAvn1sg==', @RoleCitizen, N'Коваленко Роман Тарасович', '1975-09-28', N'Паспорт НК № 530211', N'2766452996', N'+380956976153', N'м. Вінниця, вул. Коцюбинського, 42А, кв. 51'),
(N'veronika.naumenko', N'veronika.naumenko1942@gmail.com', N'AQAAAAIAAYagAAAAECycyHMp+5xx0IPtgEjq9cnH4LL0vEH8Avze0Z4bdf+dWziz5iWJ2tb03mF8nReBIg==', @RoleCitizen, N'Науменко Вероніка Вікторівна', '1942-07-23', N'ID-картка № 001877931', N'1554456189', N'+380999949556', N'м. Вінниця, вул. Замостянська, 46, кв. 16'),
(N'b.kharchenko', N'kharchenkob1943@gmail.com', N'AQAAAAIAAYagAAAAEJgLbN9D9fBf0B9TatlzVI5DjVRPqZO+lhGmYu/Gwkk9uJSg3YVNENj2TOFx/S3o0A==', @RoleCitizen, N'Харченко Богдан Леонідович', '1943-08-10', N'Паспорт КК № 445219', N'1592748959', N'+380677249644', N'м. Вінниця, вул. Центральна, 130, кв. 9'),
(N'zsemeniuk2', N'zinaidasemeniuk57@gmail.com', N'AQAAAAIAAYagAAAAEKrgtIxyTFYfvtVuic4CpZXoiDLt/8E2/b0Gn85G3USO0Xd6C/MYqggzMvef/DFtIw==', @RoleCitizen, N'Семенюк Зінаїда Анатоліївна', '1960-08-24', N'ID-картка № 001165994', N'2215130882', N'+380943090824', N'м. Вінниця, вул. Некрасова, 10, кв. 18'),
(N'liliia.korol60', N'liliia_korol@gmail.com', N'AQAAAAIAAYagAAAAEPQj5p5LwWQPnUVqN3TprZxQVT9uAuZucd3Ag0QPtQ9AX02e2xdBMnD2O8YLFT9SEQ==', @RoleCitizen, N'Король Лілія Анатоліївна', '1953-09-11', N'ID-картка № 003100905', N'1961228523', N'+380992188655', N'м. Вінниця, вул. Замостянська, 1Б, кв. 36'),
(N'ivan.matsiuk', N'i.matsiuk@gmail.com', N'AQAAAAIAAYagAAAAEFo1xPkOoFn1rQKqV3O93qjkyiVnwSutE9B+diyjxDnek3Ga8eYqFbZhepQH4I73HQ==', @RoleCitizen, N'Мацюк Іван Віталійович', '1970-12-20', N'ID-картка № 001909659', N'2592129311', N'+380915643822', N'м. Вінниця, вул. Ляхова, 42, кв. 7'),
(N'k.levytskyi80', N'levytskyi.k48@gmail.com', N'AQAAAAIAAYagAAAAECrM0NMsJF1/4O5fjY71dAovnt/SRVHHi9iYp8bPV0iEea2uen6Bi1+m38pSGXQBiQ==', @RoleCitizen, N'Левицький Костянтин Михайлович', '1999-03-09', N'ID-картка № 003039886', N'3622766013', N'+380507476599', N'м. Вінниця, вул. Соборна, 2, кв. 77'),
(N'l.klymenko13', N'l.klymenko89@gmail.com', N'AQAAAAIAAYagAAAAEEtXBK+OejYFVIWdsB87qNoHcae/TSRjsUPuSCYWbH36FpQSxAgnBtVW70D2yH1Mmg==', @RoleCitizen, N'Клименко Любов Володимирівна', '1989-12-04', N'ID-картка № 003101017', N'3284544182', N'+380916982720', N'м. Вінниця, вул. Володимирська, 20А'),
(N'o.myroshnychenko', N'myroshnychenkoo72@gmail.com', N'AQAAAAIAAYagAAAAELJ3Z7MtDkhgsE4D06NdTqMuFbEoKkL+RXWtNshklFDHcJejuE8y4aXSBjsOYE0fiw==', @RoleCitizen, N'Мирошниченко Олександр Андрійович', '1998-01-03', N'ID-картка № 003333211', N'3579757514', N'+380677909713', N'м. Вінниця, вул. Київська, 125, кв. 13'),
(N'y.vasylenko44', N'y.vasylenko44@gmail.com', N'AQAAAAIAAYagAAAAEO9hJlVx5M1mjcxfOAQGPLp56JajMlylWGrbuoz03TQMEb1R7lJFbPap5xaExVGhag==', @RoleCitizen, N'Василенко Євген Денисович', '1944-10-11', N'ID-картка № 001466879', N'1635589297', N'+380739391929', N'м. Вінниця, вул. Козицького, 136, кв. 70'),
(N'liubov.soroka', N'l.soroka77@gmail.com', N'AQAAAAIAAYagAAAAECZg8PnAEzRp32oXvM/kcK+iMaFMusF8W3KJNma5wEDfMiDZWrH1eM7tQlcQR8mPUg==', @RoleCitizen, N'Сорока Любов Іванівна', '1977-08-11', N'ID-картка № 002062154', N'2834731686', N'+380956582264', N'м. Вінниця, вул. Пирогова, 49'),
(N'kravchenko.a', N'a.kravchenko77@gmail.com', N'AQAAAAIAAYagAAAAEE7LFNUYYQ+gQ4mub2vdWPRk3luMUzfRH7acDdMc2V1te10zt+XPXu8HebyQJAko8w==', @RoleCitizen, N'Кравченко Алла Сергіївна', '1977-03-28', N'ID-картка № 002672188', N'2821158887', N'+380733080525', N'м. Вінниця, Хмельницьке шосе, 68, кв. 3'),
(N'mshvets57', N'marharyta.shvets@gmail.com', N'AQAAAAIAAYagAAAAEJntWP9hN0BXJV7WSCqlB1KaAShV0tzrTuD7M72k0ke3GM2w3I9fohLGFt0dz53byQ==', @RoleCitizen, N'Швець Маргарита Михайлівна', '1957-01-18', N'Паспорт ТН № 807589', N'2083710484', N'+380987421828', N'м. Вінниця, вул. Шевченка, 72, кв. 5'),
(N'vovk.v93', N'valentyna_vovk@gmail.com', N'AQAAAAIAAYagAAAAEHQ2B8cgrejITUlw6ZwpdG0Y8Dg5z0WCKG5C0BbXGWMke6PlAW4j/VIU5r/DdGCbkQ==', @RoleCitizen, N'Вовк Валентина Іванівна', '1993-09-15', N'ID-картка № 002852756', N'3422673247', N'+380973684141', N'м. Вінниця, просп. Космонавтів, 84'),
(N'oostapchuk', N'olha.ostapchuk@gmail.com', N'AQAAAAIAAYagAAAAEMUxa556ZCf4nIjGx+uWx4U6stpekW7x6xtewC3GF1MuChaOBKWcGsW67MpTlXHQ1g==', @RoleCitizen, N'Остапчук Ольга Миколаївна', '1983-04-22', N'ID-картка № 001726414', N'3042781605', N'+380934960139', N'м. Вінниця, просп. Космонавтів, 118, кв. 41'),
(N'daryna.mazur00', N'd.mazur@gmail.com', N'AQAAAAIAAYagAAAAEEaeimmpg+PMMK2fLjTvYVg3rZ+iAUfNlcjIXR8dr/AJSWC6dQbJrwwL/7y3S0vIzA==', @RoleCitizen, N'Мазур Дарина Михайлівна', '2000-03-19', N'ID-картка № 003480032', N'3660391844', N'+380687039894', N'м. Вінниця, вул. Грушевського, 10А'),
(N'vmaksymenko', N'volodymyr.maksymenko10@gmail.com', N'AQAAAAIAAYagAAAAEHOvOPynCm27XhhuLSpB/YJ5IMtfxvV/JLBGA7RFiDiTlR1tGdeFXrjuAFoStTxVIw==', @RoleCitizen, N'Максименко Володимир Михайлович', '1974-12-02', N'Паспорт СР № 960708', N'2736437757', N'+380669310657', N'м. Вінниця, вул. Максимовича, 120, кв. 23'),
(N'bprykhodko', N'b.prykhodko77@gmail.com', N'AQAAAAIAAYagAAAAEJAE3WFv5FAsFMawox4pQR8NPywAYl9jhCp4/19jlg4Sp/25GoWQN5lAiDgQm374WA==', @RoleCitizen, N'Приходько Богдан Євгенович', '1977-08-03', N'Паспорт СК № 205565', N'2833937837', N'+380954703236', N'м. Вінниця, вул. Келецька, 7, кв. 71'),
(N'khavryliuk', N'kostiantyn_havryliuk1961@gmail.com', N'AQAAAAIAAYagAAAAEG1r6up2fTAN3lBLuz4btu4Wzu/mX4QkWO69NLBs2uEExXqLWMzqXvl8vL8w5PfWEg==', @RoleCitizen, N'Гаврилюк Костянтин Ігорович', '1961-06-18', N'ID-картка № 003118046', N'2244966596', N'+380688275049', N'м. Вінниця, вул. Київська, 41, кв. 47'),
(N'savchenko.t97', N't.savchenko97@gmail.com', N'AQAAAAIAAYagAAAAEAgDv7aAj/1ORcPLJP/Lb7H+khWmspeN8bDYNdYJ+k7Kl1YuHGBs9JAQivMHG6TgPw==', @RoleCitizen, N'Савченко Тетяна Михайлівна', '1997-02-09', N'ID-картка № 001735953', N'3546923661', N'+380631653976', N'м. Вінниця, вул. Соборна, 74, кв. 32'),
(N'zinchenko.p17', N'zinchenkop1987@gmail.com', N'AQAAAAIAAYagAAAAEFapVxG6DJtHkkVDpuHub5WqgMH3Sn+dVlJ5f3IJCBoq63piWet5RUoUR5xtgxKH4Q==', @RoleCitizen, N'Зінченко Павло Богданович', '1987-02-11', N'ID-картка № 001614327', N'3181876394', N'+380637842692', N'м. Вінниця, вул. Центральна, 82, кв. 83'),
(N'kkolisnyk3', N'kolisnyk.k52@gmail.com', N'AQAAAAIAAYagAAAAEICleZLUaZZ/UUZu0PTCCcuivt2ua7FSh85kGDU8s6NhXyfgu2yPOto9uHGnf1Tf9w==', @RoleCitizen, N'Колісник Катерина Русланівна', '1968-09-10', N'ID-картка № 001917510', N'2509026689', N'+380732906119', N'м. Вінниця, вул. Тарнавського, 121'),
(N'levchenko.o', N'levchenkoo1950@gmail.com', N'AQAAAAIAAYagAAAAENtKw8eB+o4iQq2ilx4jWRFKPUQQLWGT0brbL+Hu0/GgpACL/Yyft7JCE/nEx7nmyA==', @RoleCitizen, N'Левченко Олег Романович', '1950-12-23', N'ID-картка № 001553885', N'1861961750', N'+380942331007', N'м. Вінниця, вул. Привокзальна, 122, кв. 91'),
(N'daryna.chernenko01', N'daryna_chernenko01@gmail.com', N'AQAAAAIAAYagAAAAEOq1Ewi2hUq8NTZMBOwtsDSVZQ74Diaqi5R5HzvHktRG6tQnozM3tyQeBn4jRqNc7g==', @RoleCitizen, N'Черненко Дарина Дмитрівна', '2001-10-23', N'ID-картка № 003538860', N'3718650327', N'+380636945590', N'м. Вінниця, вул. Чехова, 57, кв. 82'),
(N'skovalchuk', N'kovalchuk.s72@gmail.com', N'AQAAAAIAAYagAAAAEDAGam7C1ryRDBnhutfNHZhOaFn6Vyx1s//osHHgslZrmPG0iz0xc8zQcRG1jRpAkA==', @RoleCitizen, N'Ковальчук Сергій Петрович', '1974-11-24', N'Паспорт СК № 167239', N'2735651518', N'+380969231362', N'м. Вінниця, вул. Тарнавського, 48, кв. 10'),
(N'amazepa48', N'anatoliimazepa48@gmail.com', N'AQAAAAIAAYagAAAAEEficxfm1klX7brpat9ZZct+j7BXwqpOILA9K2b+x/gL5teW0H9N/ct6JQohqnikfA==', @RoleCitizen, N'Мазепа Анатолій Михайлович', '1948-04-20', N'ID-картка № 001124227', N'1764214230', N'+380944418761', N'м. Вінниця, вул. Козицького, 40, кв. 68'),
(N'serhii.shvets87', N'serhiishvets1987@gmail.com', N'AQAAAAIAAYagAAAAEEB/AsdR4h6xXw5OeHr1QLdGIsjD3SsEmfRjAtuzBeFLHu/WyrSVJnh9zV4DZwHoOA==', @RoleCitizen, N'Швець Сергій Максимович', '1987-07-13', N'Паспорт ВК № 303964', N'3197055835', N'+380736724916', N'м. Вінниця, вул. Володимирська, 74, кв. 47'),
(N'mazur.p27', N'pavlo.mazur88@gmail.com', N'AQAAAAIAAYagAAAAECJA2sdtZnJ30kN5tvpB8eIsT35oPOzBao+mL3dSyAyVcOkP3kW2CaNCdFHyynGSWg==', @RoleCitizen, N'Мазур Павло Дмитрович', '1988-01-27', N'Паспорт АМ № 729485', N'3216867670', N'+380631500120', N'м. Вінниця, вул. Козицького, 131'),
(N'v.oliinyk', N'vitalii_oliinyk18@gmail.com', N'AQAAAAIAAYagAAAAEJRy7UZGNoY68pxlbsR9dQydP6/XjGWUIaahg0QZgfNHdHl/bTRxAPzRRLuGugkTxw==', @RoleCitizen, N'Олійник Віталій Володимирович', '1972-06-09', N'ID-картка № 003458321', N'2645808911', N'+380932499773', N'м. Вінниця, вул. Пирогова, 135'),
(N'm.boiko', N'mariia.boiko36@gmail.com', N'AQAAAAIAAYagAAAAEHP71dvqrKJFRujcZyr8DeK/l3uXQvpZbii7WQc+kNL9oOx7ZevuSEcqt3PJiFOb6w==', @RoleCitizen, N'Бойко Марія Миколаївна', '1987-04-01', N'ID-картка № 001534247', N'3186702485', N'+380991686364', N'м. Вінниця, вул. Центральна, 135, кв. 38'),
(N'petro.kharchenko', N'kharchenko.p@gmail.com', N'AQAAAAIAAYagAAAAEEilcP8pSn8ilxfM33M7/Bt0mv8UBADsh8mUgDcLS/+c5xN+I6mC8m6Y/WvNPF1jpQ==', @RoleCitizen, N'Харченко Петро Вікторович', '1956-08-14', N'ID-картка № 001057021', N'2068071250', N'+380735880596', N'м. Вінниця, вул. Гагаріна, 42'),
(N'ponomarenko.a', N'alla_ponomarenko8@gmail.com', N'AQAAAAIAAYagAAAAEA04P+osGahq1LHjRvW6rgm14vgmL5wDMOuGIecD6H0ltZDQ2reRyJcTRwPakWgTJA==', @RoleCitizen, N'Пономаренко Алла Вікторівна', '1969-03-23', N'ID-картка № 001914421', N'2528494280', N'+380971897446', N'м. Вінниця, вул. Ляхова, 107, кв. 39'),
(N'hryshchenko.t60', N'hryshchenko.t1960@gmail.com', N'AQAAAAIAAYagAAAAEIgm+MnHnrJgXZ3mjt3+zTPrf1kiweTRn0Op+NdotGPZUHBILimkNK9mZjjD8ko6EQ==', @RoleCitizen, N'Грищенко Тетяна Сергіївна', '1960-03-04', N'ID-картка № 002109495', N'2197841008', N'+380637501407', N'м. Вінниця, вул. Володимирська, 74, кв. 11'),
(N'zakharchenko.t', N'zakharchenko.t3@gmail.com', N'AQAAAAIAAYagAAAAENHOm6VHSsbtoPhRX33u7Vwlj+PImwR7ab7edXiIhSKdCuAl1v4lJLJ1gpPTqws13g==', @RoleCitizen, N'Захарченко Тарас Ігорович', '1990-07-25', N'ID-картка № 002362748', N'3307826535', N'+380508171241', N'м. Вінниця, вул. Пирогова, 51, кв. 48'),
(N'o.ovcharenko31', N'ovcharenkoo1980@gmail.com', N'AQAAAAIAAYagAAAAEBeTvRUYtS8hqKLe9AeaJXDnAtGSFo0qEMAZAr0nAqfJT+URzGMxiQi4QfthUal9Ww==', @RoleCitizen, N'Овчаренко Ольга Русланівна', '1980-05-14', N'ID-картка № 001995097', N'2935456720', N'+380988926995', N'м. Вінниця, вул. Привокзальна, 42'),
(N'ivanenko.v94', N'vitalii.ivanenko94@gmail.com', N'AQAAAAIAAYagAAAAEE9uvn5A5w7HSVNZC1sANlVx/JKRExmoI2Fkgo+DKRsslI6YZ2yfve74GWhGuLeKfg==', @RoleCitizen, N'Іваненко Віталій Ярославович', '1994-09-05', N'Паспорт КВ № 401613', N'3458108531', N'+380957185533', N'м. Вінниця, вул. Київська, 139'),
(N'mnazarenko', N'marharyta_nazarenko77@gmail.com', N'AQAAAAIAAYagAAAAEGkz12D+U1DrYB5GD1GBms2sryTzR19aaPYuBDDp6GvQdHFre+Jps9734tnqnXC6cQ==', @RoleCitizen, N'Назаренко Маргарита Юріївна', '1977-10-09', N'ID-картка № 002425980', N'2840686105', N'+380632936529', N'м. Вінниця, вул. Лермонтова, 33, кв. 65'),
(N'vkravchenko53', N'kravchenko.v1950@gmail.com', N'AQAAAAIAAYagAAAAEOwtFqFzwcrJhAr144qryO/DcDnOlAlPe/SxGa30FN5Z3dyhPYjoRJVUQNIr4A5Eog==', @RoleCitizen, N'Кравченко Вероніка Юріївна', '1950-09-06', N'Паспорт МЕ № 920324', N'1851124463', N'+380991302380', N'м. Вінниця, вул. Козицького, 127, кв. 32'),
(N'y.ponomarenko7', N'yana.ponomarenko55@gmail.com', N'AQAAAAIAAYagAAAAEBJreNQjul/y1YtpwJf3fFA/8ca+NhFSYUJfQVwYZIgGi62EllRkzhLgnSk1f/THfA==', @RoleCitizen, N'Пономаренко Яна Костянтинівна', '1955-12-12', N'ID-картка № 002914894', N'2043475709', N'+380634570272', N'м. Вінниця, вул. Стахурського, 41, кв. 29'),
(N'm.moroz', N'morozm94@gmail.com', N'AQAAAAIAAYagAAAAEEo8ct/5NxtTcKsrHjzyY3ClaZiqB8WLFOWvq0Go/xSxyGmt1bBgKKdW+WDIammEaw==', @RoleCitizen, N'Мороз Микола Максимович', '1994-01-17', N'ID-картка № 002883715', N'3435036118', N'+380734804847', N'м. Вінниця, вул. Келецька, 139, кв. 63'),
(N'shevchuk.l91', N'liliia_shevchuk74@gmail.com', N'AQAAAAIAAYagAAAAEMeyCXt9tP+eeQFKi5Haa+yvQ7jURe9PA1ugvwt3ymUyi5ov5sgejFCtokKOHq26lg==', @RoleCitizen, N'Шевчук Лілія Олексіївна', '1991-10-23', N'Паспорт СР № 135226', N'3353385125', N'+380974820761', N'м. Вінниця, вул. Коцюбинського, 51'),
(N'oshvets65', N'shvets.o1965@gmail.com', N'AQAAAAIAAYagAAAAEGCkgfT4PtTidMwqQ5hWxbfXpVZ8pNugsyITUV1wEaE8N72wZsFKUiGpHfpFa7OMZQ==', @RoleCitizen, N'Швець Олена Русланівна', '1965-02-05', N'Паспорт ХК № 576331', N'2377716548', N'+380983628958', N'м. Вінниця, вул. Незалежності, 94, кв. 84'),
(N'matsiuk.t54', N't.matsiuk67@gmail.com', N'AQAAAAIAAYagAAAAEHR/4Im794+X4FvZvdtUofvPI5IbrN5gjA0hyuDKGL0FmnNUDgpCKEQHPw6EMNqvvw==', @RoleCitizen, N'Мацюк Тарас Ігорович', '1967-03-13', N'Паспорт СЕ № 956301', N'2454360478', N'+380921863206', N'м. Вінниця, вул. Незалежності, 39, кв. 89'),
(N'asoroka', N'sorokaa@gmail.com', N'AQAAAAIAAYagAAAAEF/B4zUgcd+3uu7LGSRmCx+QuW7NW+Cqa/H6s/9qZ4Xkg9/Dq9euL1pMNggI7MxTrg==', @RoleCitizen, N'Сорока Анастасія Ігорівна', '2005-07-19', N'ID-картка № 002101406', N'3855146849', N'+380938282021', N'м. Вінниця, вул. Гагаріна, 79, кв. 96'),
(N'yurii.shevchuk66', N'y.shevchuk66@gmail.com', N'AQAAAAIAAYagAAAAEEGYuCtfIRWF+4fc7Ckdz7k53s9j66nTrsbdzYjQxBcqrCCNB36Nv38nb0psUGIh9Q==', @RoleCitizen, N'Шевчук Юрій Миколайович', '1966-07-27', N'ID-картка № 002916350', N'2431431852', N'+380678845513', N'м. Вінниця, вул. Грушевського, 125, кв. 92'),
(N'nina.martyniuk73', N'n.martyniuk@gmail.com', N'AQAAAAIAAYagAAAAEMc0SScZRaypIzfCexbunDj57m2zqG6+kmjKfnAZnRjmqA32ri5QUBZDIJQYWl/PMg==', @RoleCitizen, N'Мартинюк Ніна Сергіївна', '1973-12-03', N'ID-картка № 002076568', N'2700044980', N'+380934871145', N'м. Вінниця, Хмельницьке шосе, 51, кв. 11'),
(N'alla.stelmakh', N'a.stelmakh@gmail.com', N'AQAAAAIAAYagAAAAEAUe+hQHXsf5zxbSPcWevjTqJsUrCvppiKGhjJp+V5BHLbtaQn3YhPvynlFKu8goag==', @RoleCitizen, N'Стельмах Алла Віталіївна', '2002-02-28', N'ID-картка № 001453528', N'3731438385', N'+380933637044', N'м. Вінниця, вул. Лесі Українки, 23, кв. 36');


CREATE TABLE #Emp (Login nvarchar(50) COLLATE DATABASE_DEFAULT PRIMARY KEY, Position nvarchar(100) COLLATE DATABASE_DEFAULT NOT NULL);

INSERT INTO #Emp (Login, Position) VALUES
(N'n.tymoshenko82', N'Фахівець з реєстрації місця проживання'),
(N'nazarenko.a72', N'Фахівець з реєстрації місця проживання'),
(N'y.humeniuk', N'Фахівець з реєстрації місця проживання'),
(N'dmytro.pavlenko', N'Державний реєстратор речових прав на нерухоме майно'),
(N'imyroshnychenko', N'Державний реєстратор речових прав на нерухоме майно'),
(N'mhavryliuk', N'Фахівець із соціального захисту населення'),
(N'v.ovcharenko38', N'Фахівець із соціального захисту населення'),
(N'yaroshenko.i70', N'Фахівець із соціального захисту населення'),
(N'plevytskyi', N'Державний реєстратор юридичних осіб та ФОП'),
(N'kklymenko70', N'Державний реєстратор юридичних осіб та ФОП'),
(N'alla.boiko10', N'Адміністратор ЦНАП (загальні послуги та консультації)'),
(N'lhavryliuk84', N'Адміністратор ЦНАП (загальні послуги та консультації)'),
(N'shvets.y', N'Адміністратор ЦНАП (загальні послуги та консультації)');


INSERT INTO Employees (Code_user, Position)
SELECT u.id, t.Position FROM #Emp t JOIN Users u ON u.Login = t.Login ORDER BY u.id;

CREATE TABLE #Cit (Login nvarchar(50) COLLATE DATABASE_DEFAULT PRIMARY KEY, IsPriv bit NOT NULL, Cat nvarchar(100) COLLATE DATABASE_DEFAULT NULL);

INSERT INTO #Cit (Login, IsPriv, Cat) VALUES
(N'yana.klymenko25', 0, NULL),
(N'apavlenko', 1, N'Пенсіонер'),
(N'zinchenko.p', 0, NULL),
(N'istupak', 1, N'УБД; ВПО'),
(N'a.bilous57', 1, N'Чорнобильська пільга'),
(N'l.humeniuk', 1, N'Багатодітна сім''я'),
(N'larysa.tkachenko', 0, NULL),
(N'zinchenko.r', 1, N'Пенсіонер; Чорнобильська пільга'),
(N'a.levyka', 0, NULL),
(N'viktor.rybak', 1, N'Чорнобильська пільга; Багатодітна сім''я'),
(N'martyniuk.z', 0, NULL),
(N'larysa.shaporenko', 0, NULL),
(N'nmelnyk', 1, N'Пенсіонер'),
(N'alina.yurchenko74', 0, NULL),
(N'mchumak84', 0, NULL),
(N'stelmakh.t', 1, N'Багатодітна сім''я'),
(N'tkachenko.h', 1, N'ВПО'),
(N'o.borysenko', 1, N'Багатодітна сім''я; Малозабезпечена сім''я'),
(N'p.hrytsenko', 0, NULL),
(N'rkovalenko1', 0, NULL),
(N'veronika.naumenko', 1, N'Пенсіонер'),
(N'b.kharchenko', 1, N'Пенсіонер'),
(N'zsemeniuk2', 1, N'Пенсіонер; Ветеран праці'),
(N'liliia.korol60', 1, N'Особа з інвалідністю'),
(N'ivan.matsiuk', 1, N'Особа з інвалідністю'),
(N'k.levytskyi80', 0, NULL),
(N'l.klymenko13', 1, N'Малозабезпечена сім''я'),
(N'o.myroshnychenko', 0, NULL),
(N'y.vasylenko44', 1, N'Пенсіонер'),
(N'liubov.soroka', 0, NULL),
(N'kravchenko.a', 0, NULL),
(N'mshvets57', 0, NULL),
(N'vovk.v93', 1, N'Багатодітна сім''я'),
(N'oostapchuk', 1, N'Чорнобильська пільга'),
(N'daryna.mazur00', 0, NULL),
(N'vmaksymenko', 0, NULL),
(N'bprykhodko', 0, NULL),
(N'khavryliuk', 1, N'Пенсіонер; Ветеран праці'),
(N'savchenko.t97', 1, N'Малозабезпечена сім''я'),
(N'zinchenko.p17', 1, N'УБД'),
(N'kkolisnyk3', 1, N'Чорнобильська пільга'),
(N'levchenko.o', 1, N'Пенсіонер'),
(N'daryna.chernenko01', 0, NULL),
(N'skovalchuk', 0, NULL),
(N'amazepa48', 1, N'Пенсіонер'),
(N'serhii.shvets87', 1, N'Малозабезпечена сім''я'),
(N'mazur.p27', 0, NULL),
(N'v.oliinyk', 1, N'УБД; Багатодітна сім''я'),
(N'm.boiko', 1, N'Малозабезпечена сім''я'),
(N'petro.kharchenko', 1, N'Пенсіонер; Ветеран праці'),
(N'ponomarenko.a', 0, NULL),
(N'hryshchenko.t60', 1, N'Пенсіонер; Ветеран праці'),
(N'zakharchenko.t', 1, N'Багатодітна сім''я'),
(N'o.ovcharenko31', 1, N'Багатодітна сім''я'),
(N'ivanenko.v94', 0, NULL),
(N'mnazarenko', 1, N'Багатодітна сім''я; Малозабезпечена сім''я; ВПО'),
(N'vkravchenko53', 1, N'Пенсіонер'),
(N'y.ponomarenko7', 1, N'Пенсіонер; Ветеран праці'),
(N'm.moroz', 1, N'Малозабезпечена сім''я'),
(N'shevchuk.l91', 0, NULL),
(N'oshvets65', 1, N'Пенсіонер; Ветеран праці'),
(N'matsiuk.t54', 0, NULL),
(N'asoroka', 0, NULL),
(N'yurii.shevchuk66', 1, N'Пенсіонер; Особа з інвалідністю; ВПО'),
(N'nina.martyniuk73', 0, NULL),
(N'alla.stelmakh', 0, NULL);


INSERT INTO Citizens (Code_user, Is_privileged, Privilege_category)
SELECT u.id, t.IsPriv, t.Cat FROM #Cit t JOIN Users u ON u.Login = t.Login ORDER BY u.id;


-- ---------- 3. Розклад прийому (пн–пт, 09:00–18:00, інтервали по 30 хв) ----------
-- Вікно: 16 днів тому … 29 днів уперед (майбутнє — як у генераторі застосунку).
SELECT d, ROW_NUMBER() OVER (ORDER BY d) AS rn
INTO #W0
FROM (SELECT TOP (90) DATEADD(DAY, ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 46, @Today) AS d FROM sys.all_objects) x
WHERE DATEDIFF(DAY, '19000101', d) % 7 < 5;          -- 01.01.1900 — понеділок

DECLARE @Base int = (SELECT MIN(rn) FROM #W0 WHERE d >= @Today);
SELECT d, rn - @Base AS n INTO #W FROM #W0;          -- n = 0 — найближчий робочий день, n < 0 — минулі

CREATE TABLE #PosSvc (Position nvarchar(100) COLLATE DATABASE_DEFAULT NOT NULL, Svc nvarchar(150) COLLATE DATABASE_DEFAULT NOT NULL);

INSERT INTO #PosSvc (Position, Svc) VALUES
(N'Фахівець з реєстрації місця проживання', N'Реєстрація місця проживання'),
(N'Фахівець з реєстрації місця проживання', N'Видача витягу з реєстру територіальної громади'),
(N'Адміністратор ЦНАП (загальні послуги та консультації)', N'Видача довідки про склад сім’ї'),
(N'Фахівець з реєстрації місця проживання', N'Реєстрація місця перебування'),
(N'Фахівець з реєстрації місця проживання', N'Зняття з реєстрації місця проживання'),
(N'Державний реєстратор речових прав на нерухоме майно', N'Державна реєстрація права власності на нерухоме майно'),
(N'Державний реєстратор речових прав на нерухоме майно', N'Видача витягу з Державного реєстру речових прав на нерухоме майно'),
(N'Державний реєстратор речових прав на нерухоме майно', N'Державна реєстрація обтяжень речових прав на нерухоме майно'),
(N'Державний реєстратор речових прав на нерухоме майно', N'Виправлення помилок у Державному реєстрі речових прав'),
(N'Фахівець із соціального захисту населення', N'Оформлення житлової субсидії'),
(N'Фахівець із соціального захисту населення', N'Призначення державної соціальної допомоги малозабезпеченим сім’ям'),
(N'Фахівець із соціального захисту населення', N'Призначення допомоги при народженні дитини'),
(N'Фахівець із соціального захисту населення', N'Видача посвідчення батькам багатодітної сім’ї'),
(N'Державний реєстратор юридичних осіб та ФОП', N'Державна реєстрація створення юридичної особи'),
(N'Державний реєстратор юридичних осіб та ФОП', N'Державна реєстрація фізичної особи-підприємця'),
(N'Державний реєстратор юридичних осіб та ФОП', N'Державна реєстрація змін до відомостей про юридичну особу'),
(N'Державний реєстратор юридичних осіб та ФОП', N'Державна реєстрація змін до відомостей про ФОП'),
(N'Державний реєстратор юридичних осіб та ФОП', N'Державна реєстрація припинення підприємницької діяльності ФОП'),
(N'Адміністратор ЦНАП (загальні послуги та консультації)', N'Оформлення паспорта громадянина України для виїзду за кордон'),
(N'Адміністратор ЦНАП (загальні послуги та консультації)', N'Оформлення паспорта громадянина України у формі ID-картки');


INSERT INTO Schedules (Code_employee, Code_service, Schedule_date, Start_time, End_time)
SELECT e.id, s.id, w.d, CAST('09:00' AS time), CAST('18:00' AS time)
FROM Employees e
JOIN #PosSvc ps ON ps.Position = e.Position
JOIN AdministrativeServices s ON s.Name = ps.Svc
JOIN #W w ON w.d >= DATEADD(DAY, -16, @Today) AND w.d < DATEADD(DAY, 30, @Today)
ORDER BY w.d, e.id, s.id;

INSERT INTO TimeIntervals (Code_schedule, Start_time, End_time, Is_available)
SELECT sc.id,
       t.s,
       DATEADD(MINUTE, 30, t.s),
       CASE WHEN sc.Schedule_date > @Today OR (sc.Schedule_date = @Today AND t.s > @NowT) THEN 1 ELSE 0 END
FROM Schedules sc
CROSS JOIN (SELECT DATEADD(MINUTE, v.i * 30, CAST('09:00' AS time)) AS s
            FROM (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),(12),(13),(14),(15),(16),(17)) v(i)) t
ORDER BY sc.id, t.s;


-- ---------- 4. Заявки громадян та історія обробки ----------

CREATE TABLE #A (
    K int NOT NULL PRIMARY KEY, Cit nvarchar(50) COLLATE DATABASE_DEFAULT NOT NULL, SlotEmp nvarchar(50) COLLATE DATABASE_DEFAULT NOT NULL,
    AppEmp nvarchar(50) COLLATE DATABASE_DEFAULT NULL, Svc nvarchar(150) COLLATE DATABASE_DEFAULT NOT NULL, N int NOT NULL, StartMin int NOT NULL,
    Kind varchar(20) NOT NULL, Descr nvarchar(1000) COLLATE DATABASE_DEFAULT NULL,
    D date NULL, OrigId int NULL, ArchId int NULL, IntervalId int NULL);
CREATE TABLE #H (
    K int NOT NULL, Seq int NOT NULL, Status nvarchar(50) COLLATE DATABASE_DEFAULT NOT NULL, EmpLogin nvarchar(50) COLLATE DATABASE_DEFAULT NULL,
    Comment nvarchar(1000) COLLATE DATABASE_DEFAULT NULL, Base char(1) NOT NULL, DayOff int NOT NULL, MinOff int NOT NULL, PRIMARY KEY (K, Seq));
CREATE TABLE #Absent (Emp nvarchar(50) COLLATE DATABASE_DEFAULT NOT NULL, N int NOT NULL);

INSERT INTO #A (K, Cit, SlotEmp, AppEmp, Svc, N, StartMin, Kind, Descr) VALUES
(1, N'khavryliuk', N'imyroshnychenko', N'imyroshnychenko', N'Державна реєстрація права власності на нерухоме майно', -5, 750, 'done', NULL),
(2, N'veronika.naumenko', N'dmytro.pavlenko', N'dmytro.pavlenko', N'Державна реєстрація права власності на нерухоме майно', -6, 900, 'done', N'Реєстрація права власності на земельну ділянку на підставі договору дарування.'),
(3, N'ivan.matsiuk', N'plevytskyi', N'plevytskyi', N'Державна реєстрація змін до відомостей про юридичну особу', -9, 660, 'done', N'Внесення змін до відомостей про керівника юридичної особи.'),
(4, N'vovk.v93', N'y.humeniuk', N'y.humeniuk', N'Зняття з реєстрації місця проживання', -9, 810, 'done', NULL),
(5, N'p.hrytsenko', N'dmytro.pavlenko', N'dmytro.pavlenko', N'Виправлення помилок у Державному реєстрі речових прав', -3, 630, 'done', NULL),
(6, N'ponomarenko.a', N'yaroshenko.i70', N'yaroshenko.i70', N'Оформлення житлової субсидії', -2, 630, 'done', N'Оформлення житлової субсидії на опалювальний сезон.'),
(7, N'm.boiko', N'yaroshenko.i70', N'yaroshenko.i70', N'Призначення державної соціальної допомоги малозабезпеченим сім’ям', -5, 840, 'done', N'Прошу призначити державну соціальну допомогу малозабезпеченій сім’ї. Декларація про доходи та витрати додається.'),
(8, N'y.vasylenko44', N'lhavryliuk84', N'lhavryliuk84', N'Видача довідки про склад сім’ї', -2, 750, 'done', N'Довідка потрібна для призначення державної допомоги.'),
(9, N'veronika.naumenko', N'alla.boiko10', N'alla.boiko10', N'Видача довідки про склад сім’ї', -4, 1050, 'done', N'Довідка для оформлення субсидії.'),
(10, N'stelmakh.t', N'imyroshnychenko', N'imyroshnychenko', N'Видача витягу з Державного реєстру речових прав на нерухоме майно', -6, 960, 'done', NULL),
(11, N'yana.klymenko25', N'alla.boiko10', N'alla.boiko10', N'Видача довідки про склад сім’ї', -7, 570, 'done', N'Довідка потрібна для призначення державної допомоги.'),
(12, N'nmelnyk', N'mhavryliuk', N'mhavryliuk', N'Оформлення житлової субсидії', -7, 720, 'done', N'Прошу призначити субсидію на оплату житлово-комунальних послуг. Декларацію про доходи подаю.'),
(13, N'tkachenko.h', N'plevytskyi', N'plevytskyi', N'Державна реєстрація фізичної особи-підприємця', -9, 990, 'done', N'Реєстрація ФОП, третя група оподаткування, основний КВЕД 47.91 «Роздрібна торгівля через інтернет».'),
(14, N'mnazarenko', N'v.ovcharenko38', N'v.ovcharenko38', N'Видача посвідчення батькам багатодітної сім’ї', -6, 720, 'done', NULL),
(15, N'ivanenko.v94', N'plevytskyi', N'plevytskyi', N'Державна реєстрація фізичної особи-підприємця', -9, 570, 'done', N'Реєстрація ФОП, третя група оподаткування, основний КВЕД 96.02 «Надання послуг перукарнями».'),
(16, N'hryshchenko.t60', N'dmytro.pavlenko', N'dmytro.pavlenko', N'Видача витягу з Державного реєстру речових прав на нерухоме майно', -4, 540, 'done', N'Витяг необхідний для угоди купівлі-продажу.'),
(17, N'savchenko.t97', N'n.tymoshenko82', N'n.tymoshenko82', N'Реєстрація місця проживання', -3, 660, 'done', N'Реєстрація місця проживання за адресою: м. Вінниця, вул. Келецька, 104, кв. 36. Підстава — свідоцтво про право власності.'),
(18, N'shevchuk.l91', N'lhavryliuk84', N'lhavryliuk84', N'Оформлення паспорта громадянина України для виїзду за кордон', -2, 660, 'done', N'Оформлення закордонного паспорта, документи та фотокартку підготовлено.'),
(19, N'bprykhodko', N'plevytskyi', N'plevytskyi', N'Державна реєстрація припинення підприємницької діяльності ФОП', -1, 750, 'done', NULL),
(20, N'levchenko.o', N'nazarenko.a72', N'nazarenko.a72', N'Реєстрація місця проживання', -10, 930, 'done', NULL),
(21, N'yurii.shevchuk66', N'mhavryliuk', N'mhavryliuk', N'Оформлення житлової субсидії', -6, 960, 'done', NULL),
(22, N'mazur.p27', N'v.ovcharenko38', N'v.ovcharenko38', N'Призначення допомоги при народженні дитини', -1, 870, 'done', N'Прошу призначити допомогу при народженні дитини. Свідоцтво про народження додається.'),
(23, N'asoroka', N'plevytskyi', N'plevytskyi', N'Державна реєстрація фізичної особи-підприємця', -3, 780, 'done', N'Реєстрація ФОП, третя група оподаткування, основний КВЕД 74.20 «Діяльність у сфері фотографії».'),
(24, N'm.boiko', N'kklymenko70', N'kklymenko70', N'Державна реєстрація припинення підприємницької діяльності ФОП', -8, 570, 'done', N'Припинення підприємницької діяльності за власним рішенням.'),
(25, N'vmaksymenko', N'n.tymoshenko82', N'n.tymoshenko82', N'Видача витягу з реєстру територіальної громади', -10, 900, 'done', N'Витяг потрібен для подання до банківської установи.'),
(26, N'y.ponomarenko7', N'nazarenko.a72', N'nazarenko.a72', N'Видача витягу з реєстру територіальної громади', -8, 690, 'done', N'Витяг для подання до суду.'),
(27, N'ponomarenko.a', N'nazarenko.a72', N'nazarenko.a72', N'Видача витягу з реєстру територіальної громади', -4, 990, 'done', N'Витяг необхідний для оформлення спадщини у нотаріуса.'),
(28, N'k.levytskyi80', N'nazarenko.a72', N'nazarenko.a72', N'Реєстрація місця проживання', -5, 720, 'done', N'Прошу зареєструвати місце проживання за новою адресою у зв’язку з переїздом. Документи підготовлено.'),
(29, N'ponomarenko.a', N'alla.boiko10', N'alla.boiko10', N'Видача довідки про склад сім’ї', -2, 960, 'done', N'Довідка потрібна нотаріусу для оформлення правочину.'),
(30, N'a.bilous57', N'alla.boiko10', N'alla.boiko10', N'Оформлення паспорта громадянина України для виїзду за кордон', -9, 1020, 'done', N'Оформлення закордонного паспорта у зв’язку із закінченням строку дії попереднього.'),
(31, N'nina.martyniuk73', N'y.humeniuk', N'y.humeniuk', N'Реєстрація місця перебування', -1, 1050, 'done', N'Тимчасова реєстрація на період роботи в місті.'),
(32, N'ivanenko.v94', N'lhavryliuk84', N'lhavryliuk84', N'Оформлення паспорта громадянина України для виїзду за кордон', -7, 780, 'done', N'Оформлення закордонного паспорта у зв’язку із закінченням строку дії попереднього.'),
(33, N'stelmakh.t', N'alla.boiko10', N'alla.boiko10', N'Оформлення паспорта громадянина України у формі ID-картки', -8, 750, 'done', N'Обмін паспорта-книжечки на ID-картку.'),
(34, N'yana.klymenko25', N'n.tymoshenko82', N'n.tymoshenko82', N'Реєстрація місця перебування', -5, 660, 'done', N'Прошу внести відомості про місце перебування за адресою: м. Вінниця, вул. Київська, 10.'),
(35, N'o.ovcharenko31', N'n.tymoshenko82', N'n.tymoshenko82', N'Реєстрація місця перебування', -6, 810, 'done', N'Реєстрація місця перебування на період навчання.'),
(36, N'amazepa48', N'shvets.y', N'shvets.y', N'Оформлення паспорта громадянина України у формі ID-картки', -9, 720, 'done', NULL),
(37, N'm.moroz', N'nazarenko.a72', N'nazarenko.a72', N'Реєстрація місця проживання', -9, 750, 'rejected', N'Прошу зареєструвати місце проживання за адресою: м. Вінниця, просп. Космонавтів, 120, кв. 89. Підстава — договір оренди житла.'),
(38, N'matsiuk.t54', N'lhavryliuk84', N'lhavryliuk84', N'Оформлення паспорта громадянина України у формі ID-картки', -7, 990, 'rejected', N'Обмін паспорта-книжечки на ID-картку.'),
(39, N'larysa.tkachenko', N'y.humeniuk', N'y.humeniuk', N'Видача витягу з реєстру територіальної громади', -5, 1020, 'rejected', N'Витяг потрібен для подання до банківської установи.'),
(40, N'zinchenko.p17', N'plevytskyi', N'plevytskyi', N'Державна реєстрація створення юридичної особи', -8, 870, 'rejected', N'Реєстрація створення юридичної особи — ТОВ «Смарт Логістик Плюс». Рішення засновників підготовлено.'),
(41, N'oostapchuk', N'shvets.y', N'shvets.y', N'Видача довідки про склад сім’ї', -5, 630, 'rejected', NULL),
(42, N'yana.klymenko25', N'plevytskyi', N'plevytskyi', N'Державна реєстрація фізичної особи-підприємця', -7, 690, 'rejected', NULL),
(43, N'v.oliinyk', N'y.humeniuk', N'y.humeniuk', N'Видача витягу з реєстру територіальної громади', -8, 540, 'rejected', N'Витяг потрібен для подання до банківської установи.'),
(44, N'hryshchenko.t60', N'shvets.y', N'shvets.y', N'Видача довідки про склад сім’ї', -2, 570, 'rejected', N'Довідка необхідна для подання до закладу освіти.'),
(45, N'savchenko.t97', N'plevytskyi', N'plevytskyi', N'Державна реєстрація змін до відомостей про ФОП', -4, 750, 'cancel_self', N'Додавання нового виду діяльності — КВЕД 56.10 «Діяльність ресторанів».'),
(46, N'v.oliinyk', N'yaroshenko.i70', N'yaroshenko.i70', N'Оформлення житлової субсидії', -5, 600, 'cancel_self', N'Оформлення житлової субсидії на опалювальний сезон.'),
(47, N'nmelnyk', N'n.tymoshenko82', N'n.tymoshenko82', N'Реєстрація місця перебування', -8, 690, 'cancel_self', NULL),
(48, N'm.moroz', N'n.tymoshenko82', N'n.tymoshenko82', N'Реєстрація місця проживання', -10, 570, 'cancel_self', N'Прошу зареєструвати місце проживання за адресою: м. Вінниця, вул. Максимовича, 33. Підстава — договір оренди житла.'),
(49, N'oshvets65', N'dmytro.pavlenko', N'dmytro.pavlenko', N'Виправлення помилок у Державному реєстрі речових прав', -4, 810, 'cancel_self', N'У витягу помилково вказано площу об’єкта нерухомості.'),
(50, N'mazur.p27', N'y.humeniuk', N'y.humeniuk', N'Зняття з реєстрації місця проживання', -9, 900, 'cancel_self', N'Зняття з реєстрації у зв’язку з продажем житла.'),
(51, N'l.humeniuk', N'y.humeniuk', N'y.humeniuk', N'Зняття з реєстрації місця проживання', -2, 690, 'cancel_admin', N'Зняття з реєстрації у зв’язку з продажем житла.'),
(52, N'p.hrytsenko', N'n.tymoshenko82', N'n.tymoshenko82', N'Видача витягу з реєстру територіальної громади', -7, 870, 'cancel_admin', N'Витяг потрібен за місцем вимоги.'),
(53, N'mazur.p27', N'dmytro.pavlenko', NULL, N'Видача витягу з Державного реєстру речових прав на нерухоме майно', 5, 780, 'absent_cancel', N'Витяг для подання до банку при оформленні кредиту.'),
(54, N'nina.martyniuk73', N'lhavryliuk84', NULL, N'Видача довідки про склад сім’ї', 2, 900, 'absent_cancel', N'Довідка потрібна для призначення державної допомоги.'),
(55, N'martyniuk.z', N'lhavryliuk84', NULL, N'Оформлення паспорта громадянина України для виїзду за кордон', 5, 720, 'absent_cancel', N'Оформлення закордонного паспорта, документи та фотокартку підготовлено.'),
(56, N'levchenko.o', N'lhavryliuk84', NULL, N'Оформлення паспорта громадянина України у формі ID-картки', 9, 750, 'retry', N'Оформлення нової ID-картки у зв’язку із закінченням строку дії.'),
(57, N'liubov.soroka', N'alla.boiko10', NULL, N'Оформлення паспорта громадянина України у формі ID-картки', 2, 810, 'retry', N'Оформлення ID-картки у зв’язку з втратою попередньої.'),
(58, N'daryna.mazur00', N'kklymenko70', N'kklymenko70', N'Державна реєстрація змін до відомостей про юридичну особу', 6, 1020, 'moved', N'Внесення змін до відомостей про керівника юридичної особи.'),
(59, N'vkravchenko53', N'dmytro.pavlenko', N'dmytro.pavlenko', N'Видача витягу з Державного реєстру речових прав на нерухоме майно', 1, 660, 'moved', N'Витяг для подання до банку при оформленні кредиту.'),
(60, N'daryna.chernenko01', N'v.ovcharenko38', N'v.ovcharenko38', N'Призначення допомоги при народженні дитини', 5, 780, 'moved', N'Прошу призначити допомогу при народженні дитини. Свідоцтво про народження додається.'),
(61, N'istupak', N'n.tymoshenko82', N'n.tymoshenko82', N'Видача витягу з реєстру територіальної громади', 3, 570, 'moved', N'Витяг потрібен за місцем вимоги.'),
(62, N'o.borysenko', N'v.ovcharenko38', N'v.ovcharenko38', N'Видача посвідчення батькам багатодітної сім’ї', 5, 570, 'new', N'У сім’ї троє дітей, свідоцтва про народження та фотокартки підготовлено.'),
(63, N'mazur.p27', N'v.ovcharenko38', N'v.ovcharenko38', N'Призначення допомоги при народженні дитини', 0, 990, 'new', N'Оформлення допомоги при народженні другої дитини.'),
(64, N'oostapchuk', N'n.tymoshenko82', N'n.tymoshenko82', N'Реєстрація місця перебування', 7, 690, 'new', N'Тимчасова реєстрація на період роботи в місті.'),
(65, N'tkachenko.h', N'imyroshnychenko', N'imyroshnychenko', N'Державна реєстрація права власності на нерухоме майно', 12, 1050, 'new', N'Реєстрація права власності на земельну ділянку на підставі договору дарування.'),
(66, N'o.borysenko', N'mhavryliuk', N'mhavryliuk', N'Видача посвідчення батькам багатодітної сім’ї', 2, 750, 'new', N'У сім’ї троє дітей, свідоцтва про народження та фотокартки підготовлено.'),
(67, N'ivanenko.v94', N'dmytro.pavlenko', N'dmytro.pavlenko', N'Державна реєстрація обтяжень речових прав на нерухоме майно', 1, 900, 'new', N'Реєстрація іпотеки на підставі іпотечного договору.'),
(68, N'mazur.p27', N'shvets.y', N'shvets.y', N'Оформлення паспорта громадянина України у формі ID-картки', 10, 930, 'new', N'Обмін паспорта-книжечки на ID-картку.'),
(69, N'alla.stelmakh', N'n.tymoshenko82', N'n.tymoshenko82', N'Видача витягу з реєстру територіальної громади', 12, 1050, 'new', NULL),
(70, N'vmaksymenko', N'dmytro.pavlenko', N'dmytro.pavlenko', N'Державна реєстрація обтяжень речових прав на нерухоме майно', 0, 930, 'new', N'Реєстрація іпотеки на підставі іпотечного договору.'),
(71, N'nmelnyk', N'imyroshnychenko', N'imyroshnychenko', N'Видача витягу з Державного реєстру речових прав на нерухоме майно', 3, 990, 'new', N'Витяг необхідний для угоди купівлі-продажу.'),
(72, N'm.moroz', N'yaroshenko.i70', N'yaroshenko.i70', N'Призначення державної соціальної допомоги малозабезпеченим сім’ям', 6, 750, 'new', N'Прошу призначити державну соціальну допомогу малозабезпеченій сім’ї. Декларація про доходи та витрати додається.'),
(73, N'larysa.tkachenko', N'kklymenko70', N'kklymenko70', N'Державна реєстрація змін до відомостей про ФОП', 3, 600, 'new', N'Зміна місця здійснення господарської діяльності.'),
(74, N'savchenko.t97', N'lhavryliuk84', N'lhavryliuk84', N'Оформлення паспорта громадянина України для виїзду за кордон', 4, 540, 'new', N'Оформлення закордонного паспорта, документи та фотокартку підготовлено.'),
(75, N'viktor.rybak', N'y.humeniuk', N'y.humeniuk', N'Реєстрація місця проживання', 0, 960, 'new', N'Прошу зареєструвати місце проживання за адресою: м. Вінниця, вул. Ляхова, 90А, кв. 8. Підстава — договір оренди житла.'),
(76, N'zinchenko.p17', N'kklymenko70', N'kklymenko70', N'Державна реєстрація фізичної особи-підприємця', 0, 1020, 'new', N'Реєстрація ФОП, третя група оподаткування, основний КВЕД 47.91 «Роздрібна торгівля через інтернет».'),
(77, N'vovk.v93', N'nazarenko.a72', N'nazarenko.a72', N'Реєстрація місця проживання', 7, 630, 'new', N'Прошу зареєструвати місце проживання за адресою: м. Вінниця, вул. Гагаріна, 117, кв. 13. Підстава — договір оренди житла.'),
(78, N'veronika.naumenko', N'alla.boiko10', N'alla.boiko10', N'Оформлення паспорта громадянина України для виїзду за кордон', 7, 840, 'new', NULL),
(79, N'mazur.p27', N'nazarenko.a72', N'nazarenko.a72', N'Видача витягу з реєстру територіальної громади', 6, 930, 'new', NULL),
(80, N'veronika.naumenko', N'imyroshnychenko', N'imyroshnychenko', N'Видача витягу з Державного реєстру речових прав на нерухоме майно', 10, 630, 'new', N'Потрібен витяг про зареєстровані права на квартиру.'),
(81, N'daryna.chernenko01', N'n.tymoshenko82', N'n.tymoshenko82', N'Реєстрація місця перебування', 0, 900, 'new', NULL),
(82, N'zakharchenko.t', N'n.tymoshenko82', N'n.tymoshenko82', N'Реєстрація місця перебування', 1, 990, 'new', N'Реєстрація місця перебування на період навчання.'),
(83, N'vmaksymenko', N'imyroshnychenko', N'imyroshnychenko', N'Державна реєстрація обтяжень речових прав на нерухоме майно', 0, 900, 'new', N'Реєстрація іпотеки на підставі іпотечного договору.'),
(84, N'yana.klymenko25', N'shvets.y', N'shvets.y', N'Оформлення паспорта громадянина України у формі ID-картки', 1, 690, 'new', N'Оформлення нової ID-картки у зв’язку із закінченням строку дії.'),
(85, N'b.kharchenko', N'alla.boiko10', N'alla.boiko10', N'Видача довідки про склад сім’ї', 0, 930, 'new', N'Довідка потрібна для призначення державної допомоги.'),
(86, N'viktor.rybak', N'imyroshnychenko', N'imyroshnychenko', N'Видача витягу з Державного реєстру речових прав на нерухоме майно', 2, 720, 'new', N'Витяг необхідний для угоди купівлі-продажу.'),
(87, N'kravchenko.a', N'shvets.y', N'shvets.y', N'Оформлення паспорта громадянина України у формі ID-картки', 10, 540, 'new', N'Оформлення ID-картки у зв’язку з втратою попередньої.'),
(88, N'm.boiko', N'dmytro.pavlenko', N'dmytro.pavlenko', N'Державна реєстрація обтяжень речових прав на нерухоме майно', 6, 1020, 'new', NULL),
(89, N'shevchuk.l91', N'imyroshnychenko', N'imyroshnychenko', N'Видача витягу з Державного реєстру речових прав на нерухоме майно', 7, 780, 'new', N'Витяг для подання до банку при оформленні кредиту.'),
(90, N'istupak', N'y.humeniuk', N'y.humeniuk', N'Реєстрація місця проживання', 9, 810, 'new', N'Прошу зареєструвати місце проживання за адресою: м. Вінниця, вул. Замостянська, 102, кв. 88. Підстава — договір оренди житла.'),
(91, N'mchumak84', N'y.humeniuk', N'y.humeniuk', N'Реєстрація місця проживання', 2, 810, 'new', NULL),
(92, N'oostapchuk', N'imyroshnychenko', N'imyroshnychenko', N'Видача витягу з Державного реєстру речових прав на нерухоме майно', 7, 600, 'new', N'Витяг для подання до банку при оформленні кредиту.'),
(93, N'mnazarenko', N'kklymenko70', N'kklymenko70', N'Державна реєстрація фізичної особи-підприємця', 5, 840, 'new', N'Реєстрація ФОП, третя група оподаткування, основний КВЕД 74.20 «Діяльність у сфері фотографії».'),
(94, N'mnazarenko', N'alla.boiko10', N'alla.boiko10', N'Оформлення паспорта громадянина України у формі ID-картки', 0, 1050, 'new', NULL),
(95, N'o.ovcharenko31', N'kklymenko70', N'kklymenko70', N'Державна реєстрація припинення підприємницької діяльності ФОП', 1, 600, 'new', N'Припинення підприємницької діяльності за власним рішенням.'),
(96, N'ponomarenko.a', N'plevytskyi', N'plevytskyi', N'Державна реєстрація змін до відомостей про юридичну особу', 4, 870, 'new', N'Зміна юридичної адреси товариства.'),
(97, N'v.oliinyk', N'imyroshnychenko', N'imyroshnychenko', N'Державна реєстрація права власності на нерухоме майно', 5, 990, 'new', N'Реєстрація права власності на квартиру за адресою: м. Вінниця, вул. Стахурського, 111. Підстава — договір купівлі-продажу.'),
(98, N'o.ovcharenko31', N'plevytskyi', N'plevytskyi', N'Державна реєстрація змін до відомостей про ФОП', 1, 570, 'new', N'Зміна місця здійснення господарської діяльності.'),
(99, N'alina.yurchenko74', N'y.humeniuk', N'y.humeniuk', N'Видача витягу з реєстру територіальної громади', 0, 930, 'new', N'Витяг потрібен для подання до банківської установи.'),
(100, N'khavryliuk', N'nazarenko.a72', N'nazarenko.a72', N'Зняття з реєстрації місця проживання', 4, 930, 'new', N'Прошу зняти з реєстрації у зв’язку зі зміною місця проживання.'),
(101, N'yana.klymenko25', N'nazarenko.a72', N'nazarenko.a72', N'Видача витягу з реєстру територіальної громади', 4, 750, 'new', N'Витяг потрібен для подання до банківської установи.'),
(102, N'matsiuk.t54', N'shvets.y', N'shvets.y', N'Оформлення паспорта громадянина України для виїзду за кордон', 8, 1020, 'new', NULL),
(103, N'levchenko.o', N'dmytro.pavlenko', N'dmytro.pavlenko', N'Видача витягу з Державного реєстру речових прав на нерухоме майно', 2, 810, 'new', N'Витяг для подання до банку при оформленні кредиту.'),
(104, N'tkachenko.h', N'y.humeniuk', N'y.humeniuk', N'Реєстрація місця перебування', 0, 990, 'new', NULL),
(105, N'levchenko.o', N'n.tymoshenko82', N'n.tymoshenko82', N'Реєстрація місця перебування', 9, 930, 'new', N'Реєстрація місця перебування на період навчання.'),
(106, N'khavryliuk', N'shvets.y', N'shvets.y', N'Оформлення паспорта громадянина України у формі ID-картки', 5, 690, 'new', NULL),
(107, N'daryna.mazur00', N'kklymenko70', N'kklymenko70', N'Державна реєстрація змін до відомостей про ФОП', 4, 690, 'new', N'Зміна місця здійснення господарської діяльності.'),
(108, N'zinchenko.p', N'n.tymoshenko82', N'n.tymoshenko82', N'Реєстрація місця проживання', 1, 900, 'new', N'Прошу зареєструвати місце проживання за адресою: м. Вінниця, вул. Козяківська, 62. Підстава — договір оренди житла.'),
(109, N'vovk.v93', N'n.tymoshenko82', N'n.tymoshenko82', N'Реєстрація місця проживання', 7, 960, 'new', N'Прошу зареєструвати місце проживання за адресою: м. Вінниця, вул. Лесі Українки, 138А, кв. 65. Підстава — договір оренди житла.'),
(110, N'k.levytskyi80', N'shvets.y', N'shvets.y', N'Оформлення паспорта громадянина України для виїзду за кордон', 2, 660, 'new', N'Оформлення закордонного паспорта у зв’язку із закінченням строку дії попереднього.'),
(111, N'o.myroshnychenko', N'alla.boiko10', N'alla.boiko10', N'Оформлення паспорта громадянина України для виїзду за кордон', 1, 630, 'new', N'Оформлення закордонного паспорта вперше.'),
(112, N'alina.yurchenko74', N'lhavryliuk84', N'lhavryliuk84', N'Оформлення паспорта громадянина України у формі ID-картки', 3, 630, 'new', N'Заміна ID-картки у зв’язку зі зміною прізвища.'),
(113, N'b.kharchenko', N'y.humeniuk', N'y.humeniuk', N'Реєстрація місця проживання', 1, 720, 'new', NULL),
(114, N'liliia.korol60', N'shvets.y', N'shvets.y', N'Оформлення паспорта громадянина України у формі ID-картки', 2, 1050, 'new', N'Оформлення ID-картки у зв’язку з втратою попередньої.'),
(115, N'p.hrytsenko', N'imyroshnychenko', N'imyroshnychenko', N'Видача витягу з Державного реєстру речових прав на нерухоме майно', 6, 960, 'new', N'Витяг необхідний для угоди купівлі-продажу.'),
(116, N'petro.kharchenko', N'dmytro.pavlenko', N'dmytro.pavlenko', N'Державна реєстрація права власності на нерухоме майно', 3, 810, 'new', NULL),
(117, N'l.humeniuk', N'shvets.y', N'shvets.y', N'Оформлення паспорта громадянина України у формі ID-картки', 6, 1020, 'new', NULL),
(118, N'stelmakh.t', N'imyroshnychenko', N'imyroshnychenko', N'Державна реєстрація права власності на нерухоме майно', 0, 1020, 'work', N'Реєстрація права власності на нерухоме майно за свідоцтвом про право на спадщину.'),
(119, N'veronika.naumenko', N'y.humeniuk', N'y.humeniuk', N'Зняття з реєстрації місця проживання', 4, 690, 'work', N'Прошу зняти з реєстрації у зв’язку зі зміною місця проживання.'),
(120, N'ivan.matsiuk', N'nazarenko.a72', N'nazarenko.a72', N'Реєстрація місця перебування', 4, 630, 'work', N'Прошу внести відомості про місце перебування за адресою: м. Вінниця, вул. Академіка Заболотного, 91, кв. 46.'),
(121, N'v.oliinyk', N'n.tymoshenko82', N'n.tymoshenko82', N'Реєстрація місця перебування', 0, 930, 'work', N'Реєстрація місця перебування на період навчання.'),
(122, N'liliia.korol60', N'lhavryliuk84', N'lhavryliuk84', N'Видача довідки про склад сім’ї', 3, 810, 'work', N'Довідка потрібна для призначення державної допомоги.'),
(123, N'oshvets65', N'lhavryliuk84', N'lhavryliuk84', N'Оформлення паспорта громадянина України у формі ID-картки', 1, 780, 'work', N'Обмін паспорта-книжечки на ID-картку.'),
(124, N'zinchenko.p17', N'dmytro.pavlenko', N'dmytro.pavlenko', N'Державна реєстрація права власності на нерухоме майно', 0, 1050, 'work', N'Реєстрація права власності на квартиру за адресою: м. Вінниця, вул. Козяківська, 101, кв. 78. Підстава — договір купівлі-продажу.'),
(125, N'k.levytskyi80', N'v.ovcharenko38', N'v.ovcharenko38', N'Призначення допомоги при народженні дитини', 2, 600, 'work', N'Оформлення допомоги при народженні другої дитини.'),
(126, N'stelmakh.t', N'lhavryliuk84', N'lhavryliuk84', N'Оформлення паспорта громадянина України для виїзду за кордон', 0, 930, 'work', N'Оформлення закордонного паспорта, документи та фотокартку підготовлено.'),
(127, N'zinchenko.p17', N'alla.boiko10', N'alla.boiko10', N'Оформлення паспорта громадянина України у формі ID-картки', 4, 780, 'work', NULL),
(128, N'levchenko.o', N'mhavryliuk', N'mhavryliuk', N'Оформлення житлової субсидії', 4, 900, 'work', N'Прошу призначити субсидію на оплату житлово-комунальних послуг. Декларацію про доходи подаю.'),
(129, N'asoroka', N'yaroshenko.i70', N'yaroshenko.i70', N'Призначення допомоги при народженні дитини', 1, 570, 'work', NULL),
(130, N'oshvets65', N'nazarenko.a72', N'nazarenko.a72', N'Видача витягу з реєстру територіальної громади', 4, 690, 'work', N'Витяг потрібен за місцем вимоги.'),
(131, N'a.bilous57', N'lhavryliuk84', N'lhavryliuk84', N'Оформлення паспорта громадянина України у формі ID-картки', 1, 810, 'work', N'Обмін паспорта-книжечки на ID-картку.'),
(132, N'shevchuk.l91', N'plevytskyi', N'plevytskyi', N'Державна реєстрація створення юридичної особи', 1, 600, 'work', N'Реєстрація створення юридичної особи — ТОВ «Смарт Логістик Плюс». Рішення засновників підготовлено.'),
(133, N'alla.stelmakh', N'n.tymoshenko82', N'n.tymoshenko82', N'Видача витягу з реєстру територіальної громади', 7, 840, 'cancel_self', N'Витяг для подання до суду.'),
(134, N'a.levyka', N'nazarenko.a72', N'nazarenko.a72', N'Видача витягу з реєстру територіальної громади', 2, 690, 'cancel_self', N'Витяг необхідний для оформлення спадщини у нотаріуса.'),
(135, N'kravchenko.a', N'y.humeniuk', N'y.humeniuk', N'Видача витягу з реєстру територіальної громади', 2, 960, 'cancel_self', NULL),
(136, N'mshvets57', N'lhavryliuk84', N'lhavryliuk84', N'Оформлення паспорта громадянина України у формі ID-картки', 1, 1020, 'cancel_self', N'Обмін паспорта-книжечки на ID-картку.'),
(137, N'stelmakh.t', N'yaroshenko.i70', N'yaroshenko.i70', N'Оформлення житлової субсидії', 2, 810, 'cancel_self', N'Прошу призначити субсидію на оплату житлово-комунальних послуг. Декларацію про доходи подаю.'),
(138, N'zinchenko.p17', N'v.ovcharenko38', N'v.ovcharenko38', N'Призначення допомоги при народженні дитини', 2, 570, 'cancel_self', N'Оформлення допомоги при народженні другої дитини.'),
(139, N'l.humeniuk', N'y.humeniuk', N'y.humeniuk', N'Реєстрація місця перебування', 8, 930, 'cancel_admin', N'Тимчасова реєстрація на період роботи в місті.'),
(140, N'zinchenko.r', N'dmytro.pavlenko', N'dmytro.pavlenko', N'Видача витягу з Державного реєстру речових прав на нерухоме майно', 3, 900, 'cancel_admin', N'Потрібен витяг про зареєстровані права на квартиру.'),
(141, N'yurii.shevchuk66', N'shvets.y', N'shvets.y', N'Оформлення паспорта громадянина України для виїзду за кордон', 10, 1050, 'cancel_admin', N'Оформлення закордонного паспорта вперше.'),
(142, N'o.ovcharenko31', N'mhavryliuk', N'mhavryliuk', N'Оформлення житлової субсидії', 1, 750, 'new', N'Оформлення житлової субсидії на опалювальний сезон.'),
(143, N'mnazarenko', N'mhavryliuk', N'mhavryliuk', N'Призначення державної соціальної допомоги малозабезпеченим сім’ям', 1, 630, 'new', NULL),
(144, N'stelmakh.t', N'yaroshenko.i70', N'yaroshenko.i70', N'Видача посвідчення батькам багатодітної сім’ї', 0, 990, 'new', N'У сім’ї троє дітей, свідоцтва про народження та фотокартки підготовлено.'),
(145, N'm.boiko', N'yaroshenko.i70', N'yaroshenko.i70', N'Призначення державної соціальної допомоги малозабезпеченим сім’ям', 0, 1020, 'work', N'Прошу призначити державну соціальну допомогу малозабезпеченій сім’ї. Декларація про доходи та витрати додається.'),
(146, N'kkolisnyk3', N'plevytskyi', N'plevytskyi', N'Державна реєстрація припинення підприємницької діяльності ФОП', 0, 960, 'new', N'Припинення підприємницької діяльності за власним рішенням.');

INSERT INTO #H (K, Seq, Status, EmpLogin, Comment, Base, DayOff, MinOff) VALUES
(1, 1, N'Нова', N'imyroshnychenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -4, 638),
(1, 2, N'В обробці', N'imyroshnychenko', N'Документи на розгляді. Очікуйте на результат.', 'D', -3, 728),
(1, 3, N'Виконана', N'imyroshnychenko', N'Право власності зареєстровано, витяг видано заявнику.', 'D', 0, 767),
(2, 1, N'Нова', N'dmytro.pavlenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -5, 829),
(2, 2, N'В обробці', N'dmytro.pavlenko', N'Документи на розгляді. Очікуйте на результат.', 'D', -4, 665),
(2, 3, N'Виконана', N'dmytro.pavlenko', N'Право власності зареєстровано, витяг видано заявнику.', 'D', 0, 927),
(3, 1, N'Нова', N'plevytskyi', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -2, 628),
(3, 2, N'В обробці', N'plevytskyi', N'Документи на розгляді. Очікуйте на результат.', 'D', -1, 694),
(3, 3, N'Виконана', N'plevytskyi', N'Зміни до відомостей про юридичну особу зареєстровано.', 'D', 0, 672),
(4, 1, N'Нова', N'y.humeniuk', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -5, 927),
(4, 2, N'В обробці', N'y.humeniuk', N'Розпочато перевірку поданих документів.', 'D', -4, 949),
(4, 3, N'Виконана', N'y.humeniuk', N'Зняття з реєстрації проведено, відомості внесено до реєстру.', 'D', 0, 826),
(5, 1, N'Нова', N'dmytro.pavlenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -6, 1071),
(5, 2, N'В обробці', N'dmytro.pavlenko', N'Документи прийнято до розгляду.', 'D', -5, 950),
(5, 3, N'Виконана', N'dmytro.pavlenko', N'Помилку виправлено, оновлений витяг видано заявнику.', 'D', 0, 648),
(6, 1, N'Нова', N'yaroshenko.i70', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -2, 593),
(6, 2, N'В обробці', N'yaroshenko.i70', N'Заявку взято в роботу, перевіряємо комплектність документів.', 'D', -1, 771),
(6, 3, N'Виконана', N'yaroshenko.i70', N'Документи прийнято, субсидію призначено.', 'D', 0, 643),
(7, 1, N'Нова', N'yaroshenko.i70', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -5, 601),
(7, 2, N'В обробці', N'yaroshenko.i70', N'Розпочато перевірку поданих документів.', 'D', -4, 1004),
(7, 3, N'Виконана', N'yaroshenko.i70', N'Документи прийнято, державну соціальну допомогу призначено.', 'D', 0, 864),
(8, 1, N'Нова', N'lhavryliuk84', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -3, 851),
(8, 2, N'В обробці', N'lhavryliuk84', N'Заявку взято в роботу, перевіряємо комплектність документів.', 'D', -2, 750),
(8, 3, N'Виконана', N'lhavryliuk84', N'Довідку про склад сім’ї видано заявнику.', 'D', 0, 773),
(9, 1, N'Нова', N'alla.boiko10', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -9, 772),
(9, 2, N'В обробці', N'alla.boiko10', N'Заявку взято в роботу, перевіряємо комплектність документів.', 'D', -8, 672),
(9, 3, N'Виконана', N'alla.boiko10', N'Довідку про склад сім’ї видано заявнику.', 'D', 0, 1061),
(10, 1, N'Нова', N'imyroshnychenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -2, 830),
(10, 2, N'В обробці', N'imyroshnychenko', N'Розпочато перевірку поданих документів.', 'D', -1, 958),
(10, 3, N'Виконана', N'imyroshnychenko', N'Витяг з Державного реєстру речових прав видано заявнику.', 'D', 0, 979),
(11, 1, N'Нова', N'alla.boiko10', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -9, 891),
(11, 2, N'В обробці', N'alla.boiko10', N'Документи на розгляді. Очікуйте на результат.', 'D', -8, 805),
(11, 3, N'Виконана', N'alla.boiko10', N'Довідку про склад сім’ї видано заявнику.', 'D', 0, 585),
(12, 1, N'Нова', N'mhavryliuk', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -5, 1046),
(12, 2, N'В обробці', N'mhavryliuk', N'Розпочато перевірку поданих документів.', 'D', -4, 566),
(12, 3, N'Виконана', N'mhavryliuk', N'Документи прийнято, субсидію призначено.', 'D', 0, 740),
(13, 1, N'Нова', N'plevytskyi', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -2, 539),
(13, 2, N'В обробці', N'plevytskyi', N'Документи на розгляді. Очікуйте на результат.', 'D', -1, 648),
(13, 3, N'Виконана', N'plevytskyi', N'ФОП зареєстровано, виписку з реєстру видано.', 'D', 0, 1008),
(14, 1, N'Нова', N'v.ovcharenko38', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -7, 982),
(14, 2, N'В обробці', N'v.ovcharenko38', N'Розпочато перевірку поданих документів.', 'D', -6, 937),
(14, 3, N'Виконана', N'v.ovcharenko38', N'Посвідчення батькам багатодітної сім’ї оформлено та видано.', 'D', 0, 745),
(15, 1, N'Нова', N'plevytskyi', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -3, 962),
(15, 2, N'В обробці', N'plevytskyi', N'Документи на розгляді. Очікуйте на результат.', 'D', -2, 961),
(15, 3, N'Виконана', N'plevytskyi', N'ФОП зареєстровано, виписку з реєстру видано.', 'D', 0, 589),
(16, 1, N'Нова', N'dmytro.pavlenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -8, 868),
(16, 2, N'В обробці', N'dmytro.pavlenko', N'Розпочато перевірку поданих документів.', 'D', -7, 749),
(16, 3, N'Виконана', N'dmytro.pavlenko', N'Витяг з Державного реєстру речових прав видано заявнику.', 'D', 0, 564),
(17, 1, N'Нова', N'n.tymoshenko82', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -4, 526),
(17, 2, N'В обробці', N'n.tymoshenko82', N'Документи на розгляді. Очікуйте на результат.', 'D', -3, 773),
(17, 3, N'Виконана', N'n.tymoshenko82', N'Місце проживання зареєстровано, відомості внесено до реєстру територіальної громади.', 'D', 0, 669),
(18, 1, N'Нова', N'lhavryliuk84', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -2, 1053),
(18, 2, N'В обробці', N'lhavryliuk84', N'Розпочато перевірку поданих документів.', 'D', -1, 607),
(18, 3, N'Виконана', N'lhavryliuk84', N'Документи прийнято, паспорт передано на виготовлення.', 'D', 0, 670),
(19, 1, N'Нова', N'plevytskyi', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -3, 531),
(19, 2, N'В обробці', N'plevytskyi', N'Документи прийнято до розгляду.', 'D', -2, 712),
(19, 3, N'Виконана', N'plevytskyi', N'Припинення підприємницької діяльності зареєстровано.', 'D', 0, 762),
(20, 1, N'Нова', N'nazarenko.a72', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -8, 1013),
(20, 2, N'В обробці', N'nazarenko.a72', N'Заявку взято в роботу, перевіряємо комплектність документів.', 'D', -7, 924),
(20, 3, N'Виконана', N'nazarenko.a72', N'Місце проживання зареєстровано, відомості внесено до реєстру територіальної громади.', 'D', 0, 958),
(21, 1, N'Нова', N'mhavryliuk', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -4, 945),
(21, 2, N'В обробці', N'mhavryliuk', N'Заявку взято в роботу, перевіряємо комплектність документів.', 'D', -3, 550),
(21, 3, N'Виконана', N'mhavryliuk', N'Документи прийнято, субсидію призначено.', 'D', 0, 973),
(22, 1, N'Нова', N'v.ovcharenko38', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -3, 659),
(22, 2, N'В обробці', N'v.ovcharenko38', N'Документи прийнято до розгляду.', 'D', -2, 858),
(22, 3, N'Виконана', N'v.ovcharenko38', N'Допомогу при народженні дитини призначено.', 'D', 0, 893),
(23, 1, N'Нова', N'plevytskyi', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -3, 1114),
(23, 2, N'В обробці', N'plevytskyi', N'Заявку взято в роботу, перевіряємо комплектність документів.', 'D', -2, 809),
(23, 3, N'Виконана', N'plevytskyi', N'ФОП зареєстровано, виписку з реєстру видано.', 'D', 0, 805),
(24, 1, N'Нова', N'kklymenko70', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -9, 1101),
(24, 2, N'В обробці', N'kklymenko70', N'Документи на розгляді. Очікуйте на результат.', 'D', -8, 968),
(24, 3, N'Виконана', N'kklymenko70', N'Припинення підприємницької діяльності зареєстровано.', 'D', 0, 593),
(25, 1, N'Нова', N'n.tymoshenko82', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -3, 1057),
(25, 2, N'В обробці', N'n.tymoshenko82', N'Заявку взято в роботу, перевіряємо комплектність документів.', 'D', -2, 991),
(25, 3, N'Виконана', N'n.tymoshenko82', N'Витяг сформовано та видано заявнику.', 'D', 0, 924),
(26, 1, N'Нова', N'nazarenko.a72', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -4, 961),
(26, 2, N'В обробці', N'nazarenko.a72', N'Заявку взято в роботу, перевіряємо комплектність документів.', 'D', -3, 867),
(26, 3, N'Виконана', N'nazarenko.a72', N'Витяг сформовано та видано заявнику.', 'D', 0, 707),
(27, 1, N'Нова', N'nazarenko.a72', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -6, 997),
(27, 2, N'В обробці', N'nazarenko.a72', N'Розпочато перевірку поданих документів.', 'D', -5, 759),
(27, 3, N'Виконана', N'nazarenko.a72', N'Витяг сформовано та видано заявнику.', 'D', 0, 1011),
(28, 1, N'Нова', N'nazarenko.a72', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -3, 791),
(28, 2, N'В обробці', N'nazarenko.a72', N'Розпочато перевірку поданих документів.', 'D', -2, 617),
(28, 3, N'Виконана', N'nazarenko.a72', N'Місце проживання зареєстровано, відомості внесено до реєстру територіальної громади.', 'D', 0, 739),
(29, 1, N'Нова', N'alla.boiko10', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -9, 923),
(29, 2, N'В обробці', N'alla.boiko10', N'Документи на розгляді. Очікуйте на результат.', 'D', -8, 828),
(29, 3, N'Виконана', N'alla.boiko10', N'Довідку про склад сім’ї видано заявнику.', 'D', 0, 982),
(30, 1, N'Нова', N'alla.boiko10', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -9, 654),
(30, 2, N'В обробці', N'alla.boiko10', N'Документи на розгляді. Очікуйте на результат.', 'D', -8, 669),
(30, 3, N'Виконана', N'alla.boiko10', N'Документи прийнято, паспорт передано на виготовлення.', 'D', 0, 1035),
(31, 1, N'Нова', N'y.humeniuk', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -2, 766),
(31, 2, N'В обробці', N'y.humeniuk', N'Документи прийнято до розгляду.', 'D', -1, 619),
(31, 3, N'Виконана', N'y.humeniuk', N'Відомості про місце перебування внесено до реєстру.', 'D', 0, 1072),
(32, 1, N'Нова', N'lhavryliuk84', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -3, 941),
(32, 2, N'В обробці', N'lhavryliuk84', N'Документи прийнято до розгляду.', 'D', -2, 711),
(32, 3, N'Виконана', N'lhavryliuk84', N'Документи прийнято, паспорт передано на виготовлення.', 'D', 0, 788),
(33, 1, N'Нова', N'alla.boiko10', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -2, 1137),
(33, 2, N'В обробці', N'alla.boiko10', N'Заявку взято в роботу, перевіряємо комплектність документів.', 'D', -1, 825),
(33, 3, N'Виконана', N'alla.boiko10', N'Документи прийнято, ID-картку передано на виготовлення.', 'D', 0, 771),
(34, 1, N'Нова', N'n.tymoshenko82', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -2, 1003),
(34, 2, N'В обробці', N'n.tymoshenko82', N'Заявку взято в роботу, перевіряємо комплектність документів.', 'D', -1, 593),
(34, 3, N'Виконана', N'n.tymoshenko82', N'Відомості про місце перебування внесено до реєстру.', 'D', 0, 668),
(35, 1, N'Нова', N'n.tymoshenko82', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -3, 1128),
(35, 2, N'В обробці', N'n.tymoshenko82', N'Документи прийнято до розгляду.', 'D', -2, 555),
(35, 3, N'Виконана', N'n.tymoshenko82', N'Відомості про місце перебування внесено до реєстру.', 'D', 0, 833),
(36, 1, N'Нова', N'shvets.y', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -6, 1050),
(36, 2, N'В обробці', N'shvets.y', N'Документи прийнято до розгляду.', 'D', -5, 642),
(36, 3, N'Виконана', N'shvets.y', N'Документи прийнято, ID-картку передано на виготовлення.', 'D', 0, 743),
(37, 1, N'Нова', N'nazarenko.a72', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -7, 746),
(37, 2, N'В обробці', N'nazarenko.a72', N'Документи прийнято до розгляду.', 'D', -6, 972),
(37, 3, N'Відхилена', N'nazarenko.a72', N'Не подано оригінал документа, що посвідчує особу. Запишіться повторно, маючи його при собі.', 'D', 0, 772),
(38, 1, N'Нова', N'lhavryliuk84', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -3, 774),
(38, 2, N'В обробці', N'lhavryliuk84', N'Документи на розгляді. Очікуйте на результат.', 'D', -2, 1008),
(38, 3, N'Відхилена', N'lhavryliuk84', N'Не подано оригінал документа, що посвідчує особу. Запишіться повторно, маючи його при собі.', 'D', 0, 1000),
(39, 1, N'Нова', N'y.humeniuk', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -6, 1062),
(39, 2, N'В обробці', N'y.humeniuk', N'Документи на розгляді. Очікуйте на результат.', 'D', -5, 629),
(39, 3, N'Відхилена', N'y.humeniuk', N'Подано неповний пакет документів. Після доукомплектування запишіться повторно.', 'D', 0, 1030),
(40, 1, N'Нова', N'plevytskyi', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -8, 1086),
(40, 2, N'В обробці', N'plevytskyi', N'Заявку взято в роботу, перевіряємо комплектність документів.', 'D', -7, 917),
(40, 3, N'Відхилена', N'plevytskyi', N'У поданих документах виявлено розбіжності у персональних даних. Після їх усунення запишіться повторно.', 'D', 0, 886),
(41, 1, N'Нова', N'shvets.y', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -7, 802),
(41, 2, N'В обробці', N'shvets.y', N'Документи на розгляді. Очікуйте на результат.', 'D', -6, 618),
(41, 3, N'Відхилена', N'shvets.y', N'Відсутній документ, що підтверджує підставу для надання послуги. Запишіться повторно після його отримання.', 'D', 0, 653),
(42, 1, N'Нова', N'plevytskyi', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -4, 888),
(42, 2, N'В обробці', N'plevytskyi', N'Документи на розгляді. Очікуйте на результат.', 'D', -3, 704),
(42, 3, N'Відхилена', N'plevytskyi', N'У поданих документах виявлено розбіжності у персональних даних. Після їх усунення запишіться повторно.', 'D', 0, 709),
(43, 1, N'Нова', N'y.humeniuk', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -6, 749),
(43, 2, N'В обробці', N'y.humeniuk', N'Документи прийнято до розгляду.', 'D', -5, 852),
(43, 3, N'Відхилена', N'y.humeniuk', N'Відсутній документ, що підтверджує підставу для надання послуги. Запишіться повторно після його отримання.', 'D', 0, 568),
(44, 1, N'Нова', N'shvets.y', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -5, 739),
(44, 2, N'В обробці', N'shvets.y', N'Документи прийнято до розгляду.', 'D', -4, 615),
(44, 3, N'Відхилена', N'shvets.y', N'Подано неповний пакет документів. Після доукомплектування запишіться повторно.', 'D', 0, 595),
(45, 1, N'Нова', N'plevytskyi', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -2, 1025),
(45, 2, N'Скасована', NULL, N'Громадянин самостійно скасував запис.', 'D', -1, 929),
(46, 1, N'Нова', N'yaroshenko.i70', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -9, 655),
(46, 2, N'Скасована', NULL, N'Громадянин самостійно скасував запис.', 'D', -1, 640),
(47, 1, N'Нова', N'n.tymoshenko82', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -3, 539),
(47, 2, N'Скасована', NULL, N'Громадянин самостійно скасував запис.', 'D', -1, 1006),
(48, 1, N'Нова', N'n.tymoshenko82', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -5, 669),
(48, 2, N'Скасована', NULL, N'Громадянин самостійно скасував запис.', 'D', -1, 748),
(49, 1, N'Нова', N'dmytro.pavlenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -5, 800),
(49, 2, N'Скасована', NULL, N'Громадянин самостійно скасував запис.', 'D', -1, 800),
(50, 1, N'Нова', N'y.humeniuk', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -3, 926),
(50, 2, N'Скасована', NULL, N'Громадянин самостійно скасував запис.', 'D', -1, 579),
(51, 1, N'Нова', N'y.humeniuk', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -6, 511),
(51, 2, N'Скасована', NULL, N'Ваш запис скасовано адміністрацією міської ради. Причина: прийом на цей день скасовано.', 'D', -1, 629),
(52, 1, N'Нова', N'n.tymoshenko82', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'D', -4, 786),
(52, 2, N'Скасована', NULL, N'Ваш запис скасовано адміністрацією міської ради. Причина: прийом на цей день скасовано.', 'D', -1, 791),
(53, 1, N'Нова', N'dmytro.pavlenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -3342),
(53, 2, N'Скасована', NULL, N'Запис скасовано через відсутність працівника. Не знайдено іншого активного працівника відповідної спеціалізації на ту саму дату й час. Будь ласка, запишіться на інший вільний проміжок часу.', 'N', 0, -1661),
(54, 1, N'Нова', N'lhavryliuk84', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -9565),
(54, 2, N'Скасована', NULL, N'Запис скасовано через відсутність працівника. Не знайдено іншого активного працівника відповідної спеціалізації на ту саму дату й час. Будь ласка, запишіться на інший вільний проміжок часу.', 'N', 0, -7965),
(55, 1, N'Нова', N'lhavryliuk84', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -2708),
(55, 2, N'Скасована', NULL, N'Запис скасовано через відсутність працівника. Не знайдено іншого активного працівника відповідної спеціалізації на ту саму дату й час. Будь ласка, запишіться на інший вільний проміжок часу.', 'N', 0, -203),
(56, 1, N'Нова', N'lhavryliuk84', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -1560),
(56, 2, N'Потребує повторного запису', NULL, N'Працівник відсутній у зазначений день, заміну на цей час підібрати не вдалося. Будь ласка, запишіться повторно на інший вільний час.', 'N', 0, -21),
(57, 1, N'Нова', N'alla.boiko10', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -9293),
(57, 2, N'Потребує повторного запису', NULL, N'Працівник відсутній у зазначений день, заміну на цей час підібрати не вдалося. Будь ласка, запишіться повторно на інший вільний час.', 'N', 0, -1124),
(58, 1, N'Нова', N'plevytskyi', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -6946),
(58, 2, N'Нова', NULL, N'Через відсутність працівника Левицький Павло Павлович запис автоматично перенесено до Клименко Костянтин Олексійович на {D} о 17:00.', 'N', 0, -6053),
(59, 1, N'Нова', N'imyroshnychenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -6565),
(59, 2, N'Нова', NULL, N'Через відсутність працівника Мирошниченко Іван Петрович запис автоматично перенесено до Павленко Дмитро Леонідович на {D} о 11:00.', 'N', 0, -4579),
(60, 1, N'Нова', N'yaroshenko.i70', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -6915),
(60, 2, N'Нова', NULL, N'Через відсутність працівника Ярошенко Інна Анатоліївна запис автоматично перенесено до Овчаренко Віктор Іванович на {D} о 13:00.', 'N', 0, -2216),
(61, 1, N'Нова', N'nazarenko.a72', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -7747),
(61, 2, N'Нова', NULL, N'Через відсутність працівника Назаренко Алла Андріївна запис автоматично перенесено до Тимошенко Наталія Юріївна на {D} о 09:30.', 'N', 0, -1436),
(62, 1, N'Нова', N'v.ovcharenko38', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -11202),
(63, 1, N'Нова', N'v.ovcharenko38', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -737),
(64, 1, N'Нова', N'n.tymoshenko82', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -2906),
(65, 1, N'Нова', N'imyroshnychenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -9032),
(66, 1, N'Нова', N'mhavryliuk', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -10453),
(67, 1, N'Нова', N'dmytro.pavlenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -3494),
(68, 1, N'Нова', N'shvets.y', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -9463),
(69, 1, N'Нова', N'n.tymoshenko82', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -5560),
(70, 1, N'Нова', N'dmytro.pavlenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -5566),
(71, 1, N'Нова', N'imyroshnychenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -5746),
(72, 1, N'Нова', N'yaroshenko.i70', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -1748),
(73, 1, N'Нова', N'kklymenko70', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -7824),
(74, 1, N'Нова', N'lhavryliuk84', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -2086),
(75, 1, N'Нова', N'y.humeniuk', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -2164),
(76, 1, N'Нова', N'kklymenko70', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -5682),
(77, 1, N'Нова', N'nazarenko.a72', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -9512),
(78, 1, N'Нова', N'alla.boiko10', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -2440),
(79, 1, N'Нова', N'nazarenko.a72', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -5574),
(80, 1, N'Нова', N'imyroshnychenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -1957),
(81, 1, N'Нова', N'n.tymoshenko82', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -6750),
(82, 1, N'Нова', N'n.tymoshenko82', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -10935),
(83, 1, N'Нова', N'imyroshnychenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -5161),
(84, 1, N'Нова', N'shvets.y', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -6664),
(85, 1, N'Нова', N'alla.boiko10', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -4121),
(86, 1, N'Нова', N'imyroshnychenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -4503),
(87, 1, N'Нова', N'shvets.y', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -4922),
(88, 1, N'Нова', N'dmytro.pavlenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -1272),
(89, 1, N'Нова', N'imyroshnychenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -10257),
(90, 1, N'Нова', N'y.humeniuk', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -10740),
(91, 1, N'Нова', N'y.humeniuk', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -1528),
(92, 1, N'Нова', N'imyroshnychenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -6703),
(93, 1, N'Нова', N'kklymenko70', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -5074),
(94, 1, N'Нова', N'alla.boiko10', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -6322),
(95, 1, N'Нова', N'kklymenko70', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -8255),
(96, 1, N'Нова', N'plevytskyi', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -1121),
(97, 1, N'Нова', N'imyroshnychenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -5655),
(98, 1, N'Нова', N'plevytskyi', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -1256),
(99, 1, N'Нова', N'y.humeniuk', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -1765),
(100, 1, N'Нова', N'nazarenko.a72', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -8378),
(101, 1, N'Нова', N'nazarenko.a72', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -10430),
(102, 1, N'Нова', N'shvets.y', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -3226),
(103, 1, N'Нова', N'dmytro.pavlenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -8074),
(104, 1, N'Нова', N'y.humeniuk', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -3525),
(105, 1, N'Нова', N'n.tymoshenko82', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -11418),
(106, 1, N'Нова', N'shvets.y', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -2280),
(107, 1, N'Нова', N'kklymenko70', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -5988),
(108, 1, N'Нова', N'n.tymoshenko82', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -6834),
(109, 1, N'Нова', N'n.tymoshenko82', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -319),
(110, 1, N'Нова', N'shvets.y', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -11427),
(111, 1, N'Нова', N'alla.boiko10', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -1092),
(112, 1, N'Нова', N'lhavryliuk84', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -8047),
(113, 1, N'Нова', N'y.humeniuk', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -6557),
(114, 1, N'Нова', N'shvets.y', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -1513),
(115, 1, N'Нова', N'imyroshnychenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -9777),
(116, 1, N'Нова', N'dmytro.pavlenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -9849),
(117, 1, N'Нова', N'shvets.y', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -8553),
(118, 1, N'Нова', N'imyroshnychenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -9360),
(118, 2, N'В обробці', N'imyroshnychenko', N'Заявку взято в роботу, перевіряємо комплектність документів.', 'N', 0, -1759),
(119, 1, N'Нова', N'y.humeniuk', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -5852),
(119, 2, N'В обробці', N'y.humeniuk', N'Документи прийнято до розгляду.', 'N', 0, -2449),
(120, 1, N'Нова', N'nazarenko.a72', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -3364),
(120, 2, N'В обробці', N'nazarenko.a72', N'Розпочато перевірку поданих документів.', 'N', 0, -578),
(121, 1, N'Нова', N'n.tymoshenko82', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -8194),
(121, 2, N'В обробці', N'n.tymoshenko82', N'Розпочато перевірку поданих документів.', 'N', 0, -2127),
(122, 1, N'Нова', N'lhavryliuk84', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -3572),
(122, 2, N'В обробці', N'lhavryliuk84', N'Документи прийнято до розгляду.', 'N', 0, -3481),
(123, 1, N'Нова', N'lhavryliuk84', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -3655),
(123, 2, N'В обробці', N'lhavryliuk84', N'Заявку взято в роботу, перевіряємо комплектність документів.', 'N', 0, -2019),
(124, 1, N'Нова', N'dmytro.pavlenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -5259),
(124, 2, N'В обробці', N'dmytro.pavlenko', N'Документи прийнято до розгляду.', 'N', 0, -962),
(125, 1, N'Нова', N'v.ovcharenko38', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -7060),
(125, 2, N'В обробці', N'v.ovcharenko38', N'Документи на розгляді. Очікуйте на результат.', 'N', 0, -6857),
(126, 1, N'Нова', N'lhavryliuk84', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -11266),
(126, 2, N'В обробці', N'lhavryliuk84', N'Документи прийнято до розгляду.', 'N', 0, -2296),
(127, 1, N'Нова', N'alla.boiko10', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -5847),
(127, 2, N'В обробці', N'alla.boiko10', N'Заявку взято в роботу, перевіряємо комплектність документів.', 'N', 0, -501),
(128, 1, N'Нова', N'mhavryliuk', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -9401),
(128, 2, N'В обробці', N'mhavryliuk', N'Документи прийнято до розгляду.', 'N', 0, -2029),
(129, 1, N'Нова', N'yaroshenko.i70', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -4577),
(129, 2, N'В обробці', N'yaroshenko.i70', N'Документи прийнято до розгляду.', 'N', 0, -1162),
(130, 1, N'Нова', N'nazarenko.a72', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -7563),
(130, 2, N'В обробці', N'nazarenko.a72', N'Розпочато перевірку поданих документів.', 'N', 0, -5254),
(131, 1, N'Нова', N'lhavryliuk84', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -3404),
(131, 2, N'В обробці', N'lhavryliuk84', N'Заявку взято в роботу, перевіряємо комплектність документів.', 'N', 0, -926),
(132, 1, N'Нова', N'plevytskyi', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -6224),
(132, 2, N'В обробці', N'plevytskyi', N'Розпочато перевірку поданих документів.', 'N', 0, -3330),
(133, 1, N'Нова', N'n.tymoshenko82', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -3942),
(133, 2, N'Скасована', NULL, N'Громадянин самостійно скасував запис.', 'N', 0, -2732),
(134, 1, N'Нова', N'nazarenko.a72', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -203),
(134, 2, N'Скасована', NULL, N'Громадянин самостійно скасував запис.', 'N', 0, -30),
(135, 1, N'Нова', N'y.humeniuk', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -7106),
(135, 2, N'Скасована', NULL, N'Громадянин самостійно скасував запис.', 'N', 0, -4218),
(136, 1, N'Нова', N'lhavryliuk84', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -4736),
(136, 2, N'Скасована', NULL, N'Громадянин самостійно скасував запис.', 'N', 0, -598),
(137, 1, N'Нова', N'yaroshenko.i70', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -2687),
(137, 2, N'Скасована', NULL, N'Громадянин самостійно скасував запис.', 'N', 0, -1425),
(138, 1, N'Нова', N'v.ovcharenko38', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -1916),
(138, 2, N'Скасована', NULL, N'Громадянин самостійно скасував запис.', 'N', 0, -1225),
(139, 1, N'Нова', N'y.humeniuk', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -3269),
(139, 2, N'Скасована', NULL, N'Ваш запис скасовано адміністрацією міської ради. Причина: прийом на цей день скасовано. Час прийому звільнено для інших громадян.', 'N', 0, -1669),
(140, 1, N'Нова', N'dmytro.pavlenko', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -9818),
(140, 2, N'Скасована', NULL, N'Ваш запис скасовано адміністрацією міської ради. Причина: прийом на цей день скасовано. Час прийому звільнено для інших громадян.', 'N', 0, -6598),
(141, 1, N'Нова', N'shvets.y', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -6983),
(141, 2, N'Скасована', NULL, N'Ваш запис скасовано адміністрацією міської ради. Причина: технічні роботи в приміщенні відділу. Час прийому звільнено для інших громадян.', 'N', 0, -1010),
(142, 1, N'Нова', N'mhavryliuk', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -10686),
(143, 1, N'Нова', N'mhavryliuk', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -3858),
(144, 1, N'Нова', N'yaroshenko.i70', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -7916),
(145, 1, N'Нова', N'yaroshenko.i70', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -3699),
(145, 2, N'В обробці', N'yaroshenko.i70', N'Документи на розгляді. Очікуйте на результат.', 'N', 0, -1846),
(146, 1, N'Нова', N'plevytskyi', N'Заявку зареєстровано. Очікуйте на опрацювання працівником.', 'N', 0, -3493);

INSERT INTO #Absent (Emp, N) VALUES
(N'dmytro.pavlenko', 5),
(N'lhavryliuk84', 2),
(N'lhavryliuk84', 5),
(N'lhavryliuk84', 9),
(N'alla.boiko10', 2),
(N'plevytskyi', 6),
(N'imyroshnychenko', 1),
(N'yaroshenko.i70', 5),
(N'nazarenko.a72', 3);


-- Дата прийому і початковий інтервал працівника
UPDATE a SET D = w.d FROM #A a JOIN #W w ON w.n = a.N;

UPDATE a SET OrigId = ti.id
FROM #A a
JOIN Users ue ON ue.Login = a.SlotEmp
JOIN Employees e ON e.Code_user = ue.id
JOIN AdministrativeServices s ON s.Name = a.Svc
JOIN Schedules sc ON sc.Code_employee = e.id AND sc.Code_service = s.id AND sc.Schedule_date = a.D
JOIN TimeIntervals ti ON ti.Code_schedule = sc.id AND ti.Start_time = DATEADD(MINUTE, a.StartMin, CAST('00:00' AS time));

IF EXISTS (SELECT 1 FROM #A WHERE OrigId IS NULL)
    THROW 50001, N'Не вдалося знайти часовий інтервал для одного зі сценаріїв заявок.', 1;

-- Скасовані / відхилені / «потребує повторного запису» заявки переносимо на закритий архівний інтервал
-- (Applications.Code_time_interval унікальний — так само робить і застосунок).
CREATE TABLE #ArchMap (K int PRIMARY KEY, IntervalId int NOT NULL);
MERGE TimeIntervals AS t
USING (SELECT a.K, ti.Code_schedule, ti.Start_time, ti.End_time
       FROM #A a JOIN TimeIntervals ti ON ti.id = a.OrigId
       WHERE a.Kind IN ('rejected', 'cancel_self', 'cancel_admin', 'absent_cancel', 'retry')) AS src
ON 1 = 0
WHEN NOT MATCHED THEN
    INSERT (Code_schedule, Start_time, End_time, Is_available) VALUES (src.Code_schedule, src.Start_time, src.End_time, 0)
OUTPUT src.K, inserted.id INTO #ArchMap (K, IntervalId);

UPDATE a SET ArchId = m.IntervalId FROM #A a JOIN #ArchMap m ON m.K = a.K;
UPDATE #A SET IntervalId = ISNULL(ArchId, OrigId);

INSERT INTO Applications (Code_citizen, Code_employee, Code_service, Code_time_interval, Submission_date, Description)
SELECT c.id, ae.id, s.id, a.IntervalId, x.Ts, a.Descr
FROM #A a
JOIN #H h ON h.K = a.K AND h.Seq = 1
CROSS APPLY (SELECT DATEADD(MINUTE, h.MinOff, DATEADD(DAY, h.DayOff, CASE h.Base WHEN 'D' THEN CAST(a.D AS datetime2(0)) ELSE @Now END)) AS Ts) x
JOIN Users uc ON uc.Login = a.Cit
JOIN Citizens c ON c.Code_user = uc.id
JOIN AdministrativeServices s ON s.Name = a.Svc
LEFT JOIN Users uae ON uae.Login = a.AppEmp
LEFT JOIN Employees ae ON ae.Code_user = uae.id
ORDER BY x.Ts, a.K;

SELECT a.K, ap.id AS AppId INTO #AppMap FROM #A a JOIN Applications ap ON ap.Code_time_interval = a.IntervalId;

INSERT INTO ApplicationHistory (Code_application, Code_status, Code_employee, Change_date, Comment)
SELECT m.AppId, st.id, e.id, x.Ts,
       REPLACE(REPLACE(h.Comment, N'{D}', CONVERT(nvarchar(10), a.D, 104)), N'{T}', N'')
FROM #H h
JOIN #A a ON a.K = h.K
JOIN #AppMap m ON m.K = h.K
JOIN ApplicationStatuses st ON st.Name = h.Status
LEFT JOIN Users u ON u.Login = h.EmpLogin
LEFT JOIN Employees e ON e.Code_user = u.id
CROSS APPLY (SELECT DATEADD(MINUTE, h.MinOff, DATEADD(DAY, h.DayOff, CASE h.Base WHEN 'D' THEN CAST(a.D AS datetime2(0)) ELSE @Now END)) AS Ts) x
ORDER BY x.Ts, m.AppId, h.Seq;

-- Інтервали, які займають заявки, закриті для запису
UPDATE ti SET Is_available = 0
FROM TimeIntervals ti
WHERE ti.id IN (SELECT OrigId FROM #A WHERE Kind IN ('new', 'work', 'done', 'moved'));

-- Дні відсутності працівників: вільні віконця закрито
UPDATE ti SET Is_available = 0
FROM #Absent ab
JOIN Users u ON u.Login = ab.Emp
JOIN Employees e ON e.Code_user = u.id
JOIN #W w ON w.n = ab.N
JOIN Schedules sc ON sc.Code_employee = e.id AND sc.Schedule_date = w.d
JOIN TimeIntervals ti ON ti.Code_schedule = sc.id;

DROP TABLE #ArchMap, #AppMap, #Absent, #H, #A, #PosSvc, #W, #W0, #Cit, #Emp;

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

PRINT N'Готово. Запустіть застосунок: він сам створить обліковий запис адміністратора.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    DECLARE @msg nvarchar(2048) = ERROR_MESSAGE();
    RAISERROR(N'Помилка наповнення: %s', 16, 1, @msg);
END CATCH;
