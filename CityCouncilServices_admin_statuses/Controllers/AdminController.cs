using System.Security.Claims;
using CityCouncilServices.Data;
using CityCouncilServices.Models;
using CityCouncilServices.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace CityCouncilServices.Controllers;

[Authorize(Policy = "Admin")]
public class AdminController(
    AppDbContext db,
    IPasswordHasher<AppUser> hasher,
    EmployeeAvailabilityService availability,
    EmployeeScheduleGenerator scheduleGenerator,
    BookingService booking,
    ServicePositionStore servicePositions) : Controller
{
    public async Task<IActionResult> Index()
    {
        ViewBag.Users = await db.Users.CountAsync();
        ViewBag.Services = await db.AdministrativeServices.CountAsync();
        ViewBag.Applications = await db.Applications.CountAsync();
        return View();
    }

    public async Task<IActionResult> Services()
    {
        await FillPositionsAsync(null);
        return View(await db.AdministrativeServices.OrderBy(x => x.Name).ToListAsync());
    }

    [HttpGet]
    public async Task<IActionResult> CreateService()
    {
        await FillPositionsAsync(null);
        return View(new AdministrativeService());
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> CreateService(AdministrativeService model, string[]? positions)
    {
        model.Name = (model.Name ?? "").Trim();
        var selected = NormalizeSelectedPositions(positions);
        if (!await ValidateServiceAsync(model, selected))
        {
            await FillPositionsAsync(selected);
            return View(model);
        }
        db.AdministrativeServices.Add(model);
        await db.SaveChangesAsync();
        await servicePositions.SetAsync(model.Name, selected);
        await scheduleGenerator.GenerateForAllEmployeesAsync();
        var responsible = await CountResponsibleEmployeesAsync(selected);
        TempData["Success"] = $"Послугу додано. Відповідальні посади: {string.Join("; ", selected)}. Працівників, які її виконуватимуть: {responsible}. Для них сформовано графіки.";
        return RedirectToAction(nameof(Services));
    }

    [HttpGet]
    public async Task<IActionResult> EditService(int id)
    {
        var service = await db.AdministrativeServices.FindAsync(id);
        if (service == null) return NotFound();
        await FillPositionsAsync(EmployeeServiceRules.GetAllowedPositions(service.Name));
        return View(service);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> EditService(AdministrativeService model, string[]? positions)
    {
        model.Name = (model.Name ?? "").Trim();
        var old = await db.AdministrativeServices.AsNoTracking().FirstOrDefaultAsync(x => x.Id == model.Id);
        if (old == null) return NotFound();
        var selected = NormalizeSelectedPositions(positions);
        if (!await ValidateServiceAsync(model, selected))
        {
            await FillPositionsAsync(selected);
            return View(model);
        }
        db.AdministrativeServices.Update(model);
        await db.SaveChangesAsync();
        await servicePositions.SetAsync(model.Name, selected, old.Name);
        await scheduleGenerator.GenerateForAllEmployeesAsync();
        var responsible = await CountResponsibleEmployeesAsync(selected);
        TempData["Success"] = $"Зміни збережено. Відповідальні посади: {string.Join("; ", selected)}. Працівників, які виконують послугу: {responsible}.";
        return RedirectToAction(nameof(Services));
    }

    private static List<string> NormalizeSelectedPositions(string[]? positions) =>
        (positions ?? Array.Empty<string>())
            .Where(p => EmployeeServiceRules.IsSupportedPosition(p))
            .Select(p => EmployeeServiceRules.Positions.First(x => string.Equals(x, p.Trim(), StringComparison.OrdinalIgnoreCase)))
            .Distinct()
            .ToList();

    private async Task<bool> ValidateServiceAsync(AdministrativeService model, List<string> selected)
    {
        if (!ModelState.IsValid) return false;
        if (string.IsNullOrWhiteSpace(model.Name))
        {
            ModelState.AddModelError("", "Вкажіть назву послуги.");
            return false;
        }
        if (await db.AdministrativeServices.AnyAsync(x => x.Name == model.Name && x.Id != model.Id))
        {
            ModelState.AddModelError("", "Послуга з такою назвою вже існує.");
            return false;
        }
        if (selected.Count == 0)
        {
            ModelState.AddModelError("", "Оберіть хоча б одну посаду, працівники якої виконуватимуть цю послугу.");
            return false;
        }
        return true;
    }

    private async Task<int> CountResponsibleEmployeesAsync(IEnumerable<string> positions)
    {
        var set = positions.ToHashSet(StringComparer.OrdinalIgnoreCase);
        var employees = await db.Employees.ToListAsync();
        return employees.Count(e => EmployeeServiceRules.CanonicalPosition(e.Position) is { } p && set.Contains(p));
    }

    /// <summary>Готує для форм послуги список посад і працівників кожної посади (вони підтягуються автоматично).</summary>
    private async Task FillPositionsAsync(IEnumerable<string>? selected)
    {
        var employees = await db.Employees.Include(x => x.User).ThenInclude(u => u.Role).OrderBy(x => x.User.FullName).ToListAsync();
        var states = await availability.GetAllAsync();
        ViewBag.Positions = EmployeeServiceRules.Positions;
        // Працівники, посада яких не збігається з довідником, не потрапляють до жодної посади — показуємо їх окремо.
        ViewBag.UnmatchedEmployees = employees
            .Where(e => EmployeeServiceRules.CanonicalPosition(e.Position) == null && e.User.Role.Name != "Адміністратор")
            .Select(e => new UnmatchedEmployee(e.Id, e.User.FullName, e.Position))
            .ToList();
        ViewBag.SelectedPositions = (selected ?? Array.Empty<string>()).ToHashSet(StringComparer.OrdinalIgnoreCase);
        var byPosition = new Dictionary<string, List<string>>();
        foreach (var position in EmployeeServiceRules.Positions)
        {
            byPosition[position] = employees
                .Where(e => EmployeeServiceRules.CanonicalPosition(e.Position) == position)
                .Select(e => e.User.FullName + (states.TryGetValue(e.Id, out var isActive) && !isActive ? " (неактивний)" : ""))
                .ToList();
        }
        ViewBag.PositionEmployees = byPosition;
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> SetEmployeePosition(int id, string? position)
    {
        var employee = await db.Employees.Include(x => x.User).FirstOrDefaultAsync(x => x.Id == id);
        if (employee == null) return NotFound();
        var canonical = EmployeeServiceRules.CanonicalPosition(position);
        if (canonical == null)
        {
            TempData["Error"] = "Оберіть посаду зі списку.";
            return RedirectToAction(nameof(Users));
        }
        employee.Position = canonical;
        await db.SaveChangesAsync();
        // Майбутні записи на послуги, які нова посада вже не дозволяє: переносимо до колег або скасовуємо зі сповіщенням.
        await DeactivateAndRedistributeAsync(employee, true);
        await scheduleGenerator.GenerateForAllEmployeesAsync();
        TempData["Success"] = $"Посаду працівника {employee.User.FullName} змінено на «{canonical}». Графіки прийому оновлено. Записи на попередні послуги перенесено: {ViewBag.Moved}; скасовано через відсутність заміни: {ViewBag.Cancelled}.";
        return RedirectToAction(nameof(Users));
    }

    public async Task<IActionResult> Users()
    {
        ViewBag.Positions = EmployeeServiceRules.Positions;
        var users = await db.Users.Include(x => x.Role).Include(x => x.Citizen).Include(x => x.Employee)
            .OrderBy(x => x.Login).ToListAsync();
        var states = await availability.GetAllAsync();
        ViewBag.EmployeeStates = states;
        return View(users);
    }

    [HttpGet] public IActionResult CreateEmployee()
    {
        ViewBag.Positions = EmployeeServiceRules.Positions;
        return View(new EmployeeCreateVm());
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> CreateEmployee(EmployeeCreateVm vm)
    {
        if (!ModelState.IsValid)
        {
            ViewBag.Positions = EmployeeServiceRules.Positions;
            return View(vm);
        }
        if (vm.DateOfBirth.Date > DateTime.Today || vm.DateOfBirth.Year < 1900)
        {
            ModelState.AddModelError(nameof(vm.DateOfBirth), "Перевірте дату народження.");
            ViewBag.Positions = EmployeeServiceRules.Positions;
            return View(vm);
        }
        if (vm.PassportType != "ID" && vm.PassportType != "Passport")
        {
            ModelState.AddModelError(nameof(vm.PassportType), "Оберіть тип документа.");
            ViewBag.Positions = EmployeeServiceRules.Positions;
            return View(vm);
        }
        var passport = vm.PassportNumber.Trim().Replace(" ", "");
        if (vm.PassportType == "ID" && !System.Text.RegularExpressions.Regex.IsMatch(passport, @"^\d{9}$"))
        {
            ModelState.AddModelError(nameof(vm.PassportNumber), "ID-картка має містити 9 цифр.");
            ViewBag.Positions = EmployeeServiceRules.Positions;
            return View(vm);
        }
        if (vm.PassportType == "Passport" && !System.Text.RegularExpressions.Regex.IsMatch(passport, @"^[А-ЯІЇЄҐ]{2}\d{6}$"))
        {
            ModelState.AddModelError(nameof(vm.PassportNumber), "Вкажіть серію та 6 цифр паспорта.");
            ViewBag.Positions = EmployeeServiceRules.Positions;
            return View(vm);
        }
        if (await db.Users.AnyAsync(x => x.Login == vm.Login || x.Email == vm.Email))
        {
            ModelState.AddModelError("", "Логін або email уже використовується.");
            ViewBag.Positions = EmployeeServiceRules.Positions;
            return View(vm);
        }
        if (!EmployeeServiceRules.IsSupportedPosition(vm.Position))
        {
            ModelState.AddModelError(nameof(vm.Position), "Оберіть посаду зі списку.");
            ViewBag.Positions = EmployeeServiceRules.Positions;
            return View(vm);
        }

        var role = await db.Roles.SingleAsync(x => x.Name == "Працівник");
        var user = new AppUser
        {
            Login = vm.Login.Trim(), Email = vm.Email.Trim(), CodeRole = role.Id,
            FullName = vm.FullName.Trim(), DateOfBirth = vm.DateOfBirth.Date,
            TaxNumber = vm.TaxNumber.Trim(),
            PassportData = vm.PassportType == "ID" ? "ID-картка № " + passport : "Паспорт " + passport[..2] + " № " + passport[2..],
            Phone = vm.Phone
        };
        user.PasswordHash = hasher.HashPassword(user, vm.Password);
        db.Users.Add(user);
        await db.SaveChangesAsync();
        var employee = new Employee { CodeUser = user.Id, Position = vm.Position.Trim() };
        db.Employees.Add(employee);
        await db.SaveChangesAsync();
        var generatedIntervals = await scheduleGenerator.GenerateForEmployeeAsync(employee.Id);
        TempData["Success"] = $"Працівника створено. Автоматично сформовано {generatedIntervals} часових інтервалів на робочі дні найближчих 30 днів (09:00–18:00).";
        return RedirectToAction(nameof(Users));
    }

    public async Task<IActionResult> Schedule(DateTime? dateFrom, DateTime? dateTo, int? employeeId, bool extraOnly = false)
    {
        var today = DateTime.Today;
        var workStart = EmployeeScheduleGenerator.WorkStart;
        var workEnd = EmployeeScheduleGenerator.WorkEnd;

        var fromDate = dateFrom.HasValue && dateFrom.Value.Date > today ? dateFrom.Value.Date : today;
        DateTime? upper = dateTo.HasValue ? dateTo.Value.Date.AddDays(1) : (extraOnly ? null : fromDate.AddDays(14));
        if (upper.HasValue && upper.Value <= fromDate) upper = fromDate.AddDays(1);

        IQueryable<Schedule> query = db.Schedules
            .Include(x => x.Employee).ThenInclude(x => x.User)
            .Include(x => x.Service)
            .Include(x => x.Intervals).ThenInclude(i => i.Application).ThenInclude(a => a!.History).ThenInclude(h => h.Status)
            .Include(x => x.Intervals).ThenInclude(i => i.Application).ThenInclude(a => a!.Citizen).ThenInclude(c => c.User)
            .Where(x => x.ScheduleDate >= fromDate);
        if (upper.HasValue) { var u = upper.Value; query = query.Where(x => x.ScheduleDate < u); }
        if (employeeId.HasValue) { var eid = employeeId.Value; query = query.Where(x => x.CodeEmployee == eid); }
        if (extraOnly) query = query.Where(x => !(x.StartTime == workStart && x.EndTime == workEnd));
        var schedules = await query
            .OrderBy(x => x.ScheduleDate).ThenBy(x => x.Employee.User.FullName).ThenBy(x => x.StartTime).ThenBy(x => x.Service.Name)
            .AsSplitQuery().ToListAsync();

        // Усі активні записи за період: інтервал вважається зайнятим не лише в «своєму» розкладі,
        // а й тоді, коли працівник уже прийматиме когось на цей час за іншою послугою.
        var bookingsQuery = db.Applications.Where(a => a.TimeInterval.Schedule.ScheduleDate >= fromDate);
        if (upper.HasValue) { var u = upper.Value; bookingsQuery = bookingsQuery.Where(a => a.TimeInterval.Schedule.ScheduleDate < u); }
        var applications = await bookingsQuery
            .Include(a => a.TimeInterval).ThenInclude(t => t.Schedule)
            .Include(a => a.Citizen).ThenInclude(c => c.User)
            .Include(a => a.Service)
            .Include(a => a.History).ThenInclude(h => h.Status)
            .AsSplitQuery().ToListAsync();
        ViewBag.Bookings = applications
            .Select(a => new { App = a, Status = ApplicationStatusRules.CurrentName(a) })
            .Where(x => !ApplicationStatusRules.ReleasesSlot(x.Status))
            .Select(x => new EmployeeBooking(
                x.App.Id,
                x.App.CodeEmployee ?? x.App.TimeInterval.Schedule.CodeEmployee,
                x.App.TimeInterval.Schedule.ScheduleDate.Date,
                x.App.TimeInterval.StartTime,
                x.App.TimeInterval.EndTime,
                x.App.Citizen.User.FullName,
                x.App.Service.Name,
                x.Status))
            .ToList();

        ViewBag.Employees = await db.Employees.Include(x => x.User).OrderBy(x => x.User.FullName).ToListAsync();
        ViewBag.EmployeeStates = await availability.GetAllAsync();
        ViewBag.Services = await db.AdministrativeServices.Where(x => x.IsActive).OrderBy(x => x.Name).ToListAsync();
        ViewBag.DateFrom = fromDate;
        ViewBag.DateTo = dateTo?.Date;
        ViewBag.FilterEmployeeId = employeeId;
        ViewBag.ExtraOnly = extraOnly;
        ViewBag.ExtraCount = await db.Schedules.CountAsync(x => x.ScheduleDate >= today && !(x.StartTime == workStart && x.EndTime == workEnd));
        return View(schedules);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> CreateSchedule(CreateScheduleVm vm)
    {
        if (!ModelState.IsValid)
        {
            TempData["Error"] = "Заповніть усі поля коректно: працівник, послуга, дата, час початку й завершення, тривалість.";
            return RedirectToAction(nameof(Schedule));
        }

        var date = vm.Date.Date;
        if (vm.End <= vm.Start || vm.DurationMinutes < 5 || vm.DurationMinutes > 240 || date < DateTime.Today)
        {
            TempData["Error"] = "Перевірте дату, час і тривалість: завершення має бути пізніше за початок, дата — не в минулому, тривалість — від 5 до 240 хв.";
            return RedirectToAction(nameof(Schedule));
        }

        // Беремо стільки повних інтервалів, скільки вміщується; залишок часу (менший за тривалість) ігнорується.
        var count = (int)((vm.End - vm.Start).TotalMinutes / vm.DurationMinutes);
        if (count < 1)
        {
            TempData["Error"] = "Між початком і завершенням не вміщається жодного інтервалу заданої тривалості.";
            return RedirectToAction(nameof(Schedule));
        }
        var effectiveEnd = vm.Start + TimeSpan.FromMinutes(count * vm.DurationMinutes);
        if (date == DateTime.Today && effectiveEnd <= DateTime.Now.TimeOfDay)
        {
            TempData["Error"] = "Цей час сьогодні вже минув. Оберіть пізніший час або іншу дату.";
            return RedirectToAction(nameof(Schedule));
        }

        var employee = await db.Employees.Include(x => x.User).FirstOrDefaultAsync(x => x.Id == vm.EmployeeId);
        var service = await db.AdministrativeServices.FirstOrDefaultAsync(x => x.Id == vm.ServiceId && x.IsActive);
        if (employee == null || service == null)
        {
            TempData["Error"] = "Оберіть коректного працівника та активну послугу.";
            return RedirectToAction(nameof(Schedule));
        }
        if (!await availability.IsActiveAsync(employee.Id))
        {
            TempData["Error"] = "Не можна створити графік для неактивного працівника.";
            return RedirectToAction(nameof(Schedule));
        }
        if (!EmployeeServiceRules.CanProvide(employee.Position, service.Name))
        {
            TempData["Error"] = $"Посада «{employee.Position}» не відповідає послузі «{service.Name}».";
            return RedirectToAction(nameof(Schedule));
        }

        await using var tx = await db.Database.BeginTransactionAsync(System.Data.IsolationLevel.Serializable);

        var conflict = await db.Schedules.Include(x => x.Service)
            .Where(x => x.CodeEmployee == vm.EmployeeId && x.ScheduleDate == date && x.StartTime < effectiveEnd && x.EndTime > vm.Start)
            .OrderBy(x => x.StartTime).FirstOrDefaultAsync();
        if (conflict != null)
        {
            TempData["Error"] = $"У працівника на {date:dd.MM.yyyy} уже є розклад {conflict.StartTime:hh\\:mm}–{conflict.EndTime:hh\\:mm} («{conflict.Service.Name}»), який перетинається з {vm.Start:hh\\:mm}–{effectiveEnd:hh\\:mm}. Оберіть час поза цим проміжком (наприклад, після {EmployeeScheduleGenerator.WorkEnd:hh\\:mm}) або інший день.";
            return RedirectToAction(nameof(Schedule));
        }

        var schedule = new Schedule { CodeEmployee = vm.EmployeeId, CodeService = vm.ServiceId, ScheduleDate = date, StartTime = vm.Start, EndTime = effectiveEnd };
        db.Schedules.Add(schedule);
        await db.SaveChangesAsync();

        var nowTime = DateTime.Now.TimeOfDay;
        var duration = TimeSpan.FromMinutes(vm.DurationMinutes);
        for (var i = 0; i < count; i++)
        {
            var t = vm.Start + TimeSpan.FromMinutes(i * vm.DurationMinutes);
            db.TimeIntervals.Add(new TimeInterval
            {
                CodeSchedule = schedule.Id,
                StartTime = t,
                EndTime = t + duration,
                IsAvailable = date > DateTime.Today || t > nowTime
            });
        }
        await db.SaveChangesAsync();
        await tx.CommitAsync();

        var trimmed = effectiveEnd < vm.End ? $" Залишок {vm.End:hh\\:mm}–… не вміщає повного інтервалу й не додавався (розклад завершується о {effectiveEnd:hh\\:mm})." : "";
        TempData["Success"] = $"Створено розклад для {employee.User.FullName} на {date:dd.MM.yyyy}: {vm.Start:hh\\:mm}–{effectiveEnd:hh\\:mm}, інтервалів: {count}.{trimmed}";
        var day = date.ToString("yyyy-MM-dd");
        return RedirectToAction(nameof(Schedule), new { dateFrom = day, dateTo = day, employeeId = vm.EmployeeId });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> ToggleEmployeeStatus(int id)
    {
        var employee = await db.Employees.Include(x => x.User).FirstOrDefaultAsync(x => x.Id == id);
        if (employee == null) return NotFound();
        var currentlyActive = await availability.IsActiveAsync(id);
        if (currentlyActive)
        {
            await DeactivateAndRedistributeAsync(employee);
            TempData["Success"] = $"{employee.User.FullName} позначений/позначена як неактивний/неактивна. Записи перенесено: {ViewBag.Moved}; скасовано: {ViewBag.Cancelled}.";
        }
        else
        {
            await availability.SetActiveAsync(id, true);
            var generatedIntervals = await scheduleGenerator.GenerateForEmployeeAsync(id);
            var now = DateTime.Now;
            var slots = await db.TimeIntervals.Include(x => x.Schedule)
                .Where(x => x.Schedule.CodeEmployee == id && x.Schedule.ScheduleDate >= now.Date &&
                    (x.Schedule.ScheduleDate > now.Date || x.StartTime > now.TimeOfDay) &&
                    !db.Applications.Any(a => a.CodeTimeInterval == x.Id))
                .ToListAsync();
            foreach (var slot in slots) slot.IsAvailable = true;
            await db.SaveChangesAsync();
            TempData["Success"] = $"{employee.User.FullName} знову активний/активна. Відкрито вільних інтервалів: {slots.Count}; автоматично додано нових: {generatedIntervals}.";
        }
        return RedirectToAction(nameof(Users));
    }

    private async Task DeactivateAndRedistributeAsync(Employee absentEmployee, bool positionChange = false)
    {
        // positionChange = true: працівник лишається активним, але записи на послуги, які його нова посада вже не дозволяє, переносяться або скасовуються.
        if (!positionChange) await availability.SetActiveAsync(absentEmployee.Id, false);
        try
        {
            await using var tx = await db.Database.BeginTransactionAsync(System.Data.IsolationLevel.Serializable);
            var now = DateTime.Now;
            var schedules = await db.Schedules.Where(x => x.CodeEmployee == absentEmployee.Id && x.ScheduleDate >= now.Date)
                .Include(x => x.Service).Include(x => x.Intervals).ToListAsync();
            if (positionChange)
                schedules = schedules.Where(x => !EmployeeServiceRules.CanProvide(absentEmployee.Position, x.Service.Name)).ToList();
            var slots = schedules.SelectMany(x => x.Intervals)
                .Where(x => x.Schedule.ScheduleDate > now.Date || x.StartTime > now.TimeOfDay).ToList();
            var slotIds = slots.Select(x => x.Id).ToList();
            var bookings = await db.Applications.Where(x => slotIds.Contains(x.CodeTimeInterval))
                .Include(x => x.History).ThenInclude(h => h.Status)
                .Include(x => x.TimeInterval).ThenInclude(t => t.Schedule)
                .Include(x => x.Service).ToListAsync();

            foreach (var slot in slots) slot.IsAvailable = false;
            var moved = 0;
            var cancelled = 0;
            var adminUserId = int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
            var adminEmployeeId = await db.Employees.Where(x => x.CodeUser == adminUserId).Select(x => (int?)x.Id).FirstOrDefaultAsync();
            var cancelledStatus = await db.ApplicationStatuses.SingleAsync(x => x.Name == "Скасована");

            foreach (var application in bookings.OrderBy(x => x.TimeInterval.StartTime))
            {
                var currentStatus = application.History.OrderByDescending(h => h.ChangeDate).FirstOrDefault()?.Status.Name ?? "Нова";
                if (new[] { "Скасована", "Виконана", "Відхилена", "Потребує повторного запису" }.Contains(currentStatus)) continue;

                var oldSlot = application.TimeInterval;
                var candidateSchedules = await db.Schedules
                    .Include(s => s.Employee).ThenInclude(e => e.User)
                    .Where(s => s.ScheduleDate == oldSlot.Schedule.ScheduleDate && s.CodeService == application.CodeService &&
                                s.CodeEmployee != absentEmployee.Id && s.StartTime <= oldSlot.StartTime && s.EndTime >= oldSlot.EndTime)
                    .ToListAsync();

                TimeInterval? replacement = null;
                foreach (var candidateSchedule in candidateSchedules)
                {
                    if (!await availability.IsActiveAsync(candidateSchedule.CodeEmployee)) continue;
                    if (!EmployeeServiceRules.CanProvide(candidateSchedule.Employee.Position, application.Service.Name)) continue;
                    var candidate = await db.TimeIntervals.FirstOrDefaultAsync(x => x.CodeSchedule == candidateSchedule.Id &&
                        x.StartTime == oldSlot.StartTime && x.EndTime == oldSlot.EndTime && x.IsAvailable &&
                        !db.Applications.Any(a => a.CodeTimeInterval == x.Id));
                    if (candidate == null || !candidate.IsAvailable) continue;
                    var existingBookings = await db.Applications
                        .Include(a => a.TimeInterval).ThenInclude(t => t.Schedule)
                        .Include(a => a.History).ThenInclude(h => h.Status)
                        .Where(a => a.CodeEmployee == candidateSchedule.CodeEmployee && a.Id != application.Id &&
                                    a.TimeInterval.Schedule.ScheduleDate == candidateSchedule.ScheduleDate)
                        .ToListAsync();
                    var hasEmployeeConflict = existingBookings.Any(a =>
                    {
                        var latest = a.History.OrderByDescending(h => h.ChangeDate).FirstOrDefault()?.Status.Name;
                        var terminal = latest is "Скасована" or "Виконана" or "Відхилена";
                        return !terminal && a.TimeInterval.StartTime < candidate.EndTime && a.TimeInterval.EndTime > candidate.StartTime;
                    });
                    if (hasEmployeeConflict) continue;
                    replacement = candidate;
                    break;
                }

                if (replacement != null)
                {
                    var newEmployee = candidateSchedules.First(s => s.Id == replacement.CodeSchedule).Employee;
                    application.CodeTimeInterval = replacement.Id;
                    application.CodeEmployee = newEmployee.Id;
                    replacement.IsAvailable = false;
                    var status = application.History.OrderByDescending(h => h.ChangeDate).FirstOrDefault()?.Status;
                    db.ApplicationHistory.Add(new ApplicationHistory
                    {
                        CodeApplication = application.Id,
                        CodeStatus = status?.Id ?? (await db.ApplicationStatuses.SingleAsync(x => x.Name == "Нова")).Id,
                        CodeEmployee = adminEmployeeId,
                        Comment = $"{(positionChange ? "Через зміну посади працівника" : "Через відсутність працівника")} {absentEmployee.User.FullName} запис автоматично перенесено до {newEmployee.User.FullName} на {oldSlot.Schedule.ScheduleDate:dd.MM.yyyy} о {oldSlot.StartTime:hh\\:mm}."
                    });
                    moved++;
                }
                else
                {
                    // Через UNIQUE Applications.Code_time_interval переносимо скасовану заявку на закритий архівний слот.
                    var archive = new TimeInterval { CodeSchedule = oldSlot.CodeSchedule, StartTime = oldSlot.StartTime, EndTime = oldSlot.EndTime, IsAvailable = false };
                    db.TimeIntervals.Add(archive);
                    await db.SaveChangesAsync();
                    application.CodeTimeInterval = archive.Id;
                    application.CodeEmployee = null;
                    db.ApplicationHistory.Add(new ApplicationHistory
                    {
                        CodeApplication = application.Id,
                        CodeStatus = cancelledStatus.Id,
                        CodeEmployee = adminEmployeeId,
                        Comment = (positionChange ? "Запис скасовано через зміну посади працівника. " : "Запис скасовано через відсутність працівника. ") + "Не знайдено іншого активного працівника відповідної спеціалізації на ту саму дату й час. Будь ласка, запишіться на інший вільний проміжок часу."
                    });
                    cancelled++;
                }
            }
            await db.SaveChangesAsync();
            await tx.CommitAsync();
            ViewBag.Moved = moved;
            ViewBag.Cancelled = cancelled;
            if (!positionChange)
                TempData["Success"] = $"Працівника деактивовано. Перенесено записів: {moved}; скасовано через відсутність заміни: {cancelled}. Вільні віконця працівника закрито.";
        }
        catch
        {
            if (!positionChange) await availability.SetActiveAsync(absentEmployee.Id, true);
            throw;
        }
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> ToggleSlot(int id, string? returnUrl)
    {
        var slot = await db.TimeIntervals.Include(x => x.Application).Include(x => x.Schedule).FirstOrDefaultAsync(x => x.Id == id);
        if (slot == null) return NotFound();
        var isPast = slot.Schedule.ScheduleDate.Date < DateTime.Today ||
                     (slot.Schedule.ScheduleDate.Date == DateTime.Today && slot.StartTime <= DateTime.Now.TimeOfDay);
        if (slot.Application != null)
            TempData["Error"] = $"До цього інтервалу прив’язана заявка №{slot.Application.Id}. Змінити його доступність не можна.";
        else if (!slot.IsAvailable && isPast)
            TempData["Error"] = "Цей час уже минув — відкрити такий інтервал не можна.";
        else if (!slot.IsAvailable && !await availability.IsActiveAsync(slot.Schedule.CodeEmployee))
            TempData["Error"] = "Неактивному працівнику не можна відкривати часові інтервали.";
        else
        {
            slot.IsAvailable = !slot.IsAvailable;
            await db.SaveChangesAsync();
            TempData["Success"] = slot.IsAvailable ? "Інтервал відкрито для запису." : "Інтервал закрито для запису.";
        }
        return !string.IsNullOrEmpty(returnUrl) && Url.IsLocalUrl(returnUrl) ? LocalRedirect(returnUrl) : RedirectToAction(nameof(Schedule));
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> ToggleService(int id)
    {
        var service = await db.AdministrativeServices.FindAsync(id);
        if (service == null) return NotFound();
        service.IsActive = !service.IsActive;
        await db.SaveChangesAsync();
        return RedirectToAction(nameof(Services));
    }

    public async Task<IActionResult> Applications(string? q, int? statusId)
    {
        var query = db.Applications
            .Include(x => x.Citizen).ThenInclude(x => x.User)
            .Include(x => x.Service)
            .Include(x => x.TimeInterval).ThenInclude(x => x.Schedule)
            .Include(x => x.History).ThenInclude(x => x.Status)
            .AsQueryable();

        if (!string.IsNullOrWhiteSpace(q))
        {
            var term = q.Trim();
            query = query.Where(x => x.Citizen.User.FullName.Contains(term) ||
                                     x.Citizen.User.Login.Contains(term) ||
                                     x.Id.ToString() == term);
        }
        if (statusId.HasValue)
            query = query.Where(x => x.History.OrderByDescending(h => h.ChangeDate)
                .Select(h => h.CodeStatus).FirstOrDefault() == statusId.Value);

        ViewBag.Statuses = await db.ApplicationStatuses.OrderBy(x => x.Name).ToListAsync();
        ViewBag.Q = q;
        ViewBag.StatusId = statusId;
        return View(await query.OrderByDescending(x => x.SubmissionDate).ToListAsync());
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> UpdateApplicationStatus(int id, int statusId, string? comment, string? q, int? filterStatusId)
    {
        var application = await db.Applications
            .Include(x => x.History).ThenInclude(h => h.Status)
            .Include(x => x.TimeInterval).ThenInclude(t => t.Schedule)
            .FirstOrDefaultAsync(x => x.Id == id);
        var status = await db.ApplicationStatuses.FindAsync(statusId);
        if (application == null || status == null) return NotFound();

        var currentName = ApplicationStatusRules.CurrentName(application);
        var current = application.History.OrderByDescending(h => h.ChangeDate)
            .ThenByDescending(h => h.Id).FirstOrDefault()?.CodeStatus;
        if (current == statusId)
        {
            TempData["Error"] = "Заявка вже має обраний статус.";
            return RedirectToAction(nameof(Applications), new { q, statusId = filterStatusId });
        }

        // Скасована/відхилена заявка звільняє свій час, тому «оживити» її не можна — інакше два громадяни
        // могли б опинитися на одному інтервалі. Громадянин має записатися повторно.
        var wasReleased = ApplicationStatusRules.ReleasesSlot(currentName);
        var willRelease = ApplicationStatusRules.ReleasesSlot(status.Name);
        if (wasReleased && !willRelease)
        {
            TempData["Error"] = $"Заявка зі статусом «{currentName}» уже звільнила свій час, тому повернути її в роботу не можна. Громадянин має записатися повторно.";
            return RedirectToAction(nameof(Applications), new { q, statusId = filterStatusId });
        }

        var adminName = User.Identity?.Name ?? "Адміністратор";
        var historyComment = status.Name == "Скасована"
            ? "Ваш запис скасовано адміністрацією міської ради."
            : $"Змінено адміністратором ({adminName}).";
        if (!string.IsNullOrWhiteSpace(comment)) historyComment += " " + comment.Trim();

        await using var tx = await db.Database.BeginTransactionAsync(System.Data.IsolationLevel.Serializable);
        var released = false;
        if (!wasReleased && willRelease)
        {
            released = await booking.ReleaseSlotAsync(application);
            if (released) historyComment += " Час прийому звільнено для інших громадян.";
        }
        db.ApplicationHistory.Add(new ApplicationHistory
        {
            CodeApplication = application.Id,
            CodeStatus = status.Id,
            CodeEmployee = null,
            ChangeDate = DateTime.Now,
            Comment = historyComment
        });
        await db.SaveChangesAsync();
        await tx.CommitAsync();
        TempData["Success"] = $"Статус заявки №{id} змінено на «{status.Name}».{(released ? " Час прийому знову доступний для запису." : "")}";
        return RedirectToAction(nameof(Applications), new { q, statusId = filterStatusId });
    }

}
