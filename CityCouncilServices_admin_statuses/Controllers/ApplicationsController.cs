using CityCouncilServices.Data;
using CityCouncilServices.Models;
using CityCouncilServices.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using System.Security.Claims;

namespace CityCouncilServices.Controllers;
public class ApplicationsController(AppDbContext db, BookingService booking, EmployeeAvailabilityService availability, EmployeeScheduleGenerator scheduleGenerator):Controller
{
 [Microsoft.AspNetCore.Authorization.Authorize(Policy="Citizen")]
 public async Task<IActionResult> Create(int serviceId)
 {
  var service=await db.AdministrativeServices.FindAsync(serviceId);
  if(service==null||!service.IsActive)return NotFound();

  // Відновлюємо відсутні інтервали для вже створених графіків перед показом
  // громадянину. Генератор є ідемпотентним і не змінює наявні закриті/зайняті слоти.
  await scheduleGenerator.GenerateForAllEmployeesAsync();

  ViewBag.Service=service;var now=DateTime.Now;
  var possibleSlots=await db.TimeIntervals.Include(x=>x.Schedule).ThenInclude(x=>x.Employee).ThenInclude(x=>x.User)
   .Include(x=>x.Schedule).ThenInclude(x=>x.Service)
   .Where(x=>x.IsAvailable&&x.Schedule.CodeService==serviceId&&(x.Schedule.ScheduleDate>now.Date||(x.Schedule.ScheduleDate==now.Date&&x.StartTime>now.TimeOfDay)))
   .OrderBy(x=>x.Schedule.ScheduleDate).ThenBy(x=>x.StartTime).ToListAsync();
  var bookedApplications=await db.Applications
   .Include(a=>a.TimeInterval).ThenInclude(t=>t.Schedule)
   .Include(a=>a.History).ThenInclude(h=>h.Status)
   .Where(a=>a.TimeInterval.Schedule.ScheduleDate>=now.Date).ToListAsync();
  var activeBookings=bookedApplications.Where(a=>ApplicationStatusRules.IsActive(ApplicationStatusRules.CurrentName(a))).ToList();
  var currentUserId=int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
  var citizenId=await db.Citizens.Where(c=>c.CodeUser==currentUserId).Select(c=>c.Id).SingleAsync();
  var myBookings=activeBookings.Where(a=>a.CodeCitizen==citizenId).ToList();
  var activeSlots=new List<TimeInterval>();
  var hiddenByMyBookings=0;
  foreach(var slot in possibleSlots)
  {
   if(!EmployeeServiceRules.CanProvide(slot.Schedule.Employee.Position, service.Name)) continue;
   if(!await availability.IsActiveAsync(slot.Schedule.CodeEmployee)) continue;
   var conflict=activeBookings.Any(a=>a.CodeEmployee==slot.Schedule.CodeEmployee &&
    a.TimeInterval.Schedule.ScheduleDate.Date==slot.Schedule.ScheduleDate.Date &&
    a.TimeInterval.StartTime<slot.EndTime && a.TimeInterval.EndTime>slot.StartTime);
   if(conflict) continue;
   // Громадянин не може мати два записи на одну дату й час — такі інтервали не пропонуємо.
   var mine=myBookings.Any(a=>a.TimeInterval.Schedule.ScheduleDate.Date==slot.Schedule.ScheduleDate.Date &&
    a.TimeInterval.StartTime<slot.EndTime && a.TimeInterval.EndTime>slot.StartTime);
   if(mine){hiddenByMyBookings++;continue;}
   activeSlots.Add(slot);
  }
  ViewBag.Slots=activeSlots;
  ViewBag.HiddenByMyBookings=hiddenByMyBookings;
  return View();
 }
 [HttpPost,ValidateAntiForgeryToken,Microsoft.AspNetCore.Authorization.Authorize(Policy="Citizen")]
 public async Task<IActionResult> Create(int serviceId,int intervalId,string? description)
 {
  var citizen=await db.Citizens.SingleAsync(x=>x.CodeUser==int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!));
  var result=await booking.CreateAsync(citizen.Id,serviceId,intervalId,description);
  TempData[result.Ok?"Success":"Error"]=result.Message;
  return result.Ok?RedirectToAction(nameof(Mine)):RedirectToAction(nameof(Create),new{serviceId});
 }
 [Microsoft.AspNetCore.Authorization.Authorize(Policy="Citizen")]
 public async Task<IActionResult> Mine()
 {
  var uid=int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
  var items=await db.Applications.Include(x=>x.Service).Include(x=>x.TimeInterval).ThenInclude(x=>x.Schedule).ThenInclude(x=>x.Employee).ThenInclude(x=>x.User)
   .Include(x=>x.History).ThenInclude(x=>x.Status)
   .Where(x=>x.Citizen.CodeUser==uid).OrderByDescending(x=>x.SubmissionDate).ToListAsync();
  return View(items);
 }
 [HttpPost,ValidateAntiForgeryToken,Microsoft.AspNetCore.Authorization.Authorize(Policy="Citizen")]
 public async Task<IActionResult> Cancel(int id)
 {
  var uid=int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
  await using var tx=await db.Database.BeginTransactionAsync(System.Data.IsolationLevel.Serializable);
  var a=await db.Applications.Include(x=>x.TimeInterval).ThenInclude(x=>x.Schedule).Include(x=>x.History).ThenInclude(x=>x.Status)
   .FirstOrDefaultAsync(x=>x.Id==id&&x.Citizen.CodeUser==uid);
  if(a==null)return NotFound();
  var current=a.History.OrderByDescending(h=>h.ChangeDate).FirstOrDefault()?.Status.Name??"Нова";
  if(new[]{"Скасована","Виконана","Відхилена"}.Contains(current))
  {TempData["Error"]="Цю заявку вже завершено або скасовано.";return RedirectToAction(nameof(Mine));}
  if(a.TimeInterval.Schedule.ScheduleDate.Date<DateTime.Today ||
     (a.TimeInterval.Schedule.ScheduleDate.Date==DateTime.Today&&a.TimeInterval.StartTime<=DateTime.Now.TimeOfDay))
  {TempData["Error"]="Скасувати можна лише майбутній запис.";return RedirectToAction(nameof(Mine));}
  var status=await db.ApplicationStatuses.SingleAsync(x=>x.Name=="Скасована");
  // If the appointment was left without a replacement because of staff absence,
  // keep the sick employee's slot closed instead of making it bookable again.
  if(current!="Потребує повторного запису")
  {
   var originalSlot=a.TimeInterval;
   // Applications.Code_time_interval is UNIQUE and NOT NULL in the existing DB.
   // Move the cancelled application to a closed archive interval, freeing the original slot.
   var archiveSlot=new TimeInterval
   {
    CodeSchedule=originalSlot.CodeSchedule,
    StartTime=originalSlot.StartTime,
    EndTime=originalSlot.EndTime,
    IsAvailable=false
   };
   db.TimeIntervals.Add(archiveSlot);
   await db.SaveChangesAsync();
   a.CodeTimeInterval=archiveSlot.Id;
   originalSlot.IsAvailable = await availability.IsActiveAsync(originalSlot.Schedule.CodeEmployee);
  }
  db.ApplicationHistory.Add(new ApplicationHistory{CodeApplication=a.Id,CodeStatus=status.Id,Comment="Громадянин самостійно скасував запис."});
  await db.SaveChangesAsync();await tx.CommitAsync();
  TempData["Success"]=$"Запис №{id} скасовано.";
  return RedirectToAction(nameof(Mine));
 }
 [Microsoft.AspNetCore.Authorization.Authorize(Roles="Громадянин,Працівник,Адміністратор")]
 public async Task<IActionResult> Details(int id)
 {
  var a=await db.Applications.Include(x=>x.Citizen).ThenInclude(x=>x.User).Include(x=>x.Service).Include(x=>x.TimeInterval).ThenInclude(x=>x.Schedule).ThenInclude(x=>x.Employee).ThenInclude(x=>x.User).Include(x=>x.History).ThenInclude(x=>x.Status).FirstOrDefaultAsync(x=>x.Id==id);
  if(a==null)return NotFound();
  if(User.IsInRole("Громадянин")&&a.Citizen.CodeUser!=int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!))return Forbid();
  return View(a);
 }
}
