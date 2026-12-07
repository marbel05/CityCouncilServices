using CityCouncilServices.Models;
using CityCouncilServices.Services;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
namespace CityCouncilServices.Data;
public static class SeedData
{
 public static async Task InitializeAsync(AppDbContext db, IPasswordHasher<AppUser> hasher, IConfiguration cfg)
 {
  if (!await db.Roles.AnyAsync()) { db.Roles.AddRange(new Role{Name="Громадянин",Description="Перегляд послуг та власні заявки"},new Role{Name="Працівник",Description="Опрацювання заявок"},new Role{Name="Адміністратор",Description="Повне адміністрування"}); await db.SaveChangesAsync(); }
  if (!await db.ApplicationStatuses.AnyAsync()) { db.ApplicationStatuses.AddRange(
    new ApplicationStatus{Name="Нова",Description="Заявку зареєстровано, очікує опрацювання."},
    new ApplicationStatus{Name="В обробці",Description="Працівник опрацьовує заявку."},
    new ApplicationStatus{Name="Виконана",Description="Адміністративну послугу надано."},
    new ApplicationStatus{Name="Відхилена",Description="Заявку відхилено."},
    new ApplicationStatus{Name="Скасована",Description="Запис скасовано громадянином або адміністратором."},
    new ApplicationStatus{Name="Потребує повторного запису",Description="Не знайдено вільного працівника на той самий час."}); await db.SaveChangesAsync(); }
  var login = cfg["SeedAdmin:Login"] ?? "admin";
  var adminPassword = cfg["SeedAdmin:Password"] ?? "CityAdmin#2026";
  var adminEmail = cfg["SeedAdmin:Email"] ?? "city.council.admin@gmail.com";
  var role = await db.Roles.SingleAsync(x => x.Name == "Адміністратор");
  var adminUser = await db.Users.Where(x => x.CodeRole == role.Id).OrderBy(x => x.Id).FirstOrDefaultAsync();
  if (adminUser == null)
  {
   adminUser = new AppUser { Login = login, Email = adminEmail, CodeRole = role.Id, FullName = cfg["SeedAdmin:FullName"] ?? "Адміністратор системи", DateOfBirth = new DateTime(1988, 4, 17), PassportData = "ID-картка № 004857213", TaxNumber = "3224958373", Phone = "+380674512806", Address = "м. Вінниця, вул. Соборна, 59" };
   adminUser.PasswordHash = hasher.HashPassword(adminUser, adminPassword);
   db.Users.Add(adminUser);
   await db.SaveChangesAsync();
   Console.WriteLine($"[SeedAdmin] Створено обліковий запис адміністратора: логін '{login}'.");
  }
  else
  {
   // Обліковий запис адміністратора вже є. Якщо логін/пароль не збігаються з appsettings.json (SeedAdmin) —
   // синхронізуємо їх (можна вимкнути: "SeedAdmin": { "ResetPasswordOnStartup": false }).
   var reset = cfg.GetValue("SeedAdmin:ResetPasswordOnStartup", true);
   var brokenHash = !adminUser.PasswordHash.StartsWith("AQAAAA", StringComparison.Ordinal);
   var changed = false;
   if (reset || brokenHash)
   {
    if (!string.Equals(adminUser.Login, login, StringComparison.OrdinalIgnoreCase) &&
        !await db.Users.AnyAsync(x => x.Login == login && x.Id != adminUser.Id))
    {
     adminUser.Login = login;
     changed = true;
    }
    if (brokenHash || hasher.VerifyHashedPassword(adminUser, adminUser.PasswordHash, adminPassword) == PasswordVerificationResult.Failed)
    {
     adminUser.PasswordHash = hasher.HashPassword(adminUser, adminPassword);
     changed = true;
    }
   }
   if (changed)
   {
    await db.SaveChangesAsync();
    Console.WriteLine($"[SeedAdmin] Логін і пароль адміністратора синхронізовано з appsettings.json: логін '{adminUser.Login}'.");
   }
  }
  if (!await db.Employees.AnyAsync(x => x.CodeUser == adminUser.Id))
  {
   db.Employees.Add(new Employee { CodeUser = adminUser.Id, Position = "Адміністратор" });
   await db.SaveChangesAsync();
  }
  // Перейменування старого варіанта назви, щоб не створювати дубль послуги.
  var oldCommunityExtract = await db.AdministrativeServices.FirstOrDefaultAsync(x => x.Name == "Надання витягу з реєстру громади");
  if (oldCommunityExtract != null && !await db.AdministrativeServices.AnyAsync(x => x.Name == "Видача витягу з реєстру територіальної громади"))
   oldCommunityExtract.Name = "Видача витягу з реєстру територіальної громади";

  // Повний стандартний каталог: 20 послуг, кожна має одну визначену посаду.
  var standardServices = new[]
  {
   new AdministrativeService { Name="Реєстрація місця проживання", Description="Реєстрація місця проживання фізичної особи.", Requirements="Заява та документ, що посвідчує особу." },
   new AdministrativeService { Name="Видача витягу з реєстру територіальної громади", Description="Формування та видача витягу з реєстру територіальної громади.", Requirements="Документ, що посвідчує особу." },
   new AdministrativeService { Name="Видача довідки про склад сім’ї", Description="Надання довідки з відомостями про склад сім’ї.", Requirements="Документ, що посвідчує особу." },
   new AdministrativeService { Name="Реєстрація місця перебування", Description="Внесення відомостей про місце перебування особи.", Requirements="Заява та документ, що посвідчує особу." },
   new AdministrativeService { Name="Зняття з реєстрації місця проживання", Description="Зняття особи з реєстрації місця проживання.", Requirements="Заява та документ, що посвідчує особу." },
   new AdministrativeService { Name="Державна реєстрація права власності на нерухоме майно", Description="Реєстрація права власності на об’єкт нерухомості.", Requirements="Документ про право власності та заява." },
   new AdministrativeService { Name="Видача витягу з Державного реєстру речових прав на нерухоме майно", Description="Надання інформації з реєстру речових прав.", Requirements="Заява та документ, що посвідчує особу." },
   new AdministrativeService { Name="Державна реєстрація обтяжень речових прав на нерухоме майно", Description="Реєстрація обтяжень речових прав на нерухомість.", Requirements="Документи, що підтверджують підставу обтяження." },
   new AdministrativeService { Name="Виправлення помилок у Державному реєстрі речових прав", Description="Внесення виправлень до відомостей реєстру речових прав.", Requirements="Заява та документи, що підтверджують правильні відомості." },
   new AdministrativeService { Name="Оформлення житлової субсидії", Description="Прийом документів для призначення житлової субсидії.", Requirements="Заява та декларація про доходи і витрати." },
   new AdministrativeService { Name="Призначення державної соціальної допомоги малозабезпеченим сім’ям", Description="Прийом заяви на державну соціальну допомогу.", Requirements="Заява, декларація про доходи та документи членів сім’ї." },
   new AdministrativeService { Name="Призначення допомоги при народженні дитини", Description="Оформлення державної допомоги при народженні дитини.", Requirements="Заява та свідоцтво про народження дитини." },
   new AdministrativeService { Name="Видача посвідчення батькам багатодітної сім’ї", Description="Оформлення посвідчення батькам багатодітної сім’ї.", Requirements="Заява, свідоцтва про народження дітей та фотокартки." },
   new AdministrativeService { Name="Державна реєстрація створення юридичної особи", Description="Реєстрація створення юридичної особи.", Requirements="Заява та рішення засновників." },
   new AdministrativeService { Name="Державна реєстрація фізичної особи-підприємця", Description="Реєстрація фізичної особи як підприємця.", Requirements="Заява та документ, що посвідчує особу." },
   new AdministrativeService { Name="Державна реєстрація змін до відомостей про юридичну особу", Description="Внесення змін до відомостей про юридичну особу.", Requirements="Заява та рішення уповноваженого органу юридичної особи." },
   new AdministrativeService { Name="Державна реєстрація змін до відомостей про ФОП", Description="Внесення змін до відомостей про фізичну особу-підприємця.", Requirements="Заява та документ, що посвідчує особу." },
   new AdministrativeService { Name="Державна реєстрація припинення підприємницької діяльності ФОП", Description="Реєстрація припинення підприємницької діяльності ФОП.", Requirements="Заява про державну реєстрацію припинення діяльності." },
   new AdministrativeService { Name="Оформлення паспорта громадянина України для виїзду за кордон", Description="Прийом документів для оформлення закордонного паспорта.", Requirements="Паспорт громадянина України та інші документи відповідно до вимог послуги." },
   new AdministrativeService { Name="Оформлення паспорта громадянина України у формі ID-картки", Description="Прийом документів для оформлення паспорта у формі ID-картки.", Requirements="Документи відповідно до підстави оформлення паспорта." }
  };
  foreach (var service in standardServices)
  {
   if (!await db.AdministrativeServices.AnyAsync(x => x.Name == service.Name))
    db.AdministrativeServices.Add(service);
  }
  await db.SaveChangesAsync();

  // Переводимо старі назви посад із попереднього наповнення БД на актуальний довідник.
  var legacyPositions = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
  {
   ["Спеціаліст відділу адміністративних послуг"] = EmployeeServiceRules.CnapAdministrator,
   ["Головний спеціаліст"] = EmployeeServiceRules.SocialProtection,
   ["Спеціаліст з реєстрації"] = EmployeeServiceRules.ResidenceRegistrar,
   ["Адміністратор ЦНАП"] = EmployeeServiceRules.CnapAdministrator,
   ["Спеціаліст з обслуговування громадян"] = EmployeeServiceRules.CnapAdministrator,
   ["Спеціаліст відділу реєстрації"] = EmployeeServiceRules.PropertyRegistrar,
   ["Головний спеціаліст ЦНАП"] = EmployeeServiceRules.CnapAdministrator,
   ["Спеціаліст з оформлення документів"] = EmployeeServiceRules.CnapAdministrator,
   ["Консультант адміністративних послуг"] = EmployeeServiceRules.CnapAdministrator,
   ["Спеціаліст відділу реєстрації місця проживання"] = EmployeeServiceRules.ResidenceRegistrar,
   ["Державний реєстратор нерухомості"] = EmployeeServiceRules.PropertyRegistrar,
   ["Спеціаліст відділу соціального захисту"] = EmployeeServiceRules.SocialProtection,
   ["Державний реєстратор бізнесу"] = EmployeeServiceRules.BusinessRegistrar
  };
  var employees = await db.Employees.ToListAsync();
  foreach (var employee in employees)
  {
   if (legacyPositions.TryGetValue(employee.Position.Trim(), out var currentPosition))
    employee.Position = currentPosition;
   else if (EmployeeServiceRules.CanonicalPosition(employee.Position) is { } canonical && canonical != employee.Position)
    employee.Position = canonical; // зайві пробіли, регістр тощо
  }
  await db.SaveChangesAsync();
 }
}
