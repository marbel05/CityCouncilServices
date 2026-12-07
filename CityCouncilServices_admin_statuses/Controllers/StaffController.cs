using CityCouncilServices.Data;using CityCouncilServices.Models;using CityCouncilServices.Services;using Microsoft.AspNetCore.Mvc;using Microsoft.EntityFrameworkCore;using System.Security.Claims;
namespace CityCouncilServices.Controllers;
[Microsoft.AspNetCore.Authorization.Authorize(Policy="Staff")]
public class StaffController(AppDbContext db, EmployeeAvailabilityService availability, BookingService booking):Controller
{
/// <summary>
 /// Робочий кабінет працівника: поточні записи громадян до нього, записи на сьогодні та архів.
 /// Адміністратор бачить записи всіх працівників.
 /// </summary>
 public async Task<IActionResult> Index(string? tab,string? q,int? statusId,int? serviceId)
 {
  var uid=int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
  var emp=await db.Employees.Include(x=>x.User).SingleOrDefaultAsync(x=>x.CodeUser==uid);
  var isAdmin=User.IsInRole("Адміністратор");
  if(!isAdmin && (emp==null || !await availability.IsActiveAsync(emp.Id))) return Forbid();

  var query=db.Applications.AsNoTracking()
   .Include(x=>x.Citizen).ThenInclude(x=>x.User).Include(x=>x.Service)
   .Include(x=>x.TimeInterval).ThenInclude(x=>x.Schedule).Include(x=>x.History).ThenInclude(x=>x.Status).AsQueryable();
  if(!isAdmin){var empId=emp!.Id;query=query.Where(x=>x.CodeEmployee==empId);}
  var all=await query.ToListAsync();

  var statuses=await db.ApplicationStatuses.OrderBy(x=>x.Id).ToListAsync();
  var today=DateTime.Today; var nowTime=DateTime.Now.TimeOfDay;
  var rows=all.Select(a=>new CabinetRow(a.Id,a.Citizen.User.FullName,a.Citizen.User.Phone,
    a.Citizen.IsPrivileged?a.Citizen.PrivilegeCategory:null,a.Service.Name,
    a.TimeInterval.Schedule.ScheduleDate.Date,a.TimeInterval.StartTime,a.TimeInterval.EndTime,
    ApplicationStatusRules.CurrentName(a),a.Description,
    ApplicationStatusRules.IsActive(ApplicationStatusRules.CurrentName(a)),a.Citizen.User.Login)).ToList();

  var current=rows.Where(r=>r.IsActive&&r.Date>=today).ToList();
  var vm=new StaffCabinetVm
  {
   EmployeeName=emp?.User.FullName??User.Identity?.Name??"",Position=emp?.Position??"",IsAdmin=isAdmin,
   Tab=tab is "today" or "current" or "archive" or "all"?tab:"current",Q=q,StatusId=statusId,ServiceId=serviceId,
   TodayCount=current.Count(r=>r.Date==today),CurrentCount=current.Count,
   NewCount=current.Count(r=>r.Status=="Нова"),InProgressCount=current.Count(r=>r.Status is "В обробці" or "В опрацюванні"),
   ArchiveCount=rows.Count(r=>!r.IsActive||r.Date<today),
   Statuses=statuses,Services=await db.AdministrativeServices.OrderBy(x=>x.Name).ToListAsync(),
   StatusIds=statuses.GroupBy(x=>x.Name).ToDictionary(g=>g.Key,g=>g.First().Id)
  };

  IEnumerable<CabinetRow> list=vm.Tab switch
  {
   "today"=>rows.Where(r=>r.IsActive&&r.Date==today),
   "archive"=>rows.Where(r=>!r.IsActive||r.Date<today),
   "all"=>rows,
   _=>rows.Where(r=>r.IsActive&&r.Date>=today)
  };
  if(!string.IsNullOrWhiteSpace(q))
  {
   var term=q.Trim();
   list=list.Where(r=>r.Citizen.Contains(term,StringComparison.OrdinalIgnoreCase)||r.ApplicationId.ToString()==term||r.Login.Contains(term,StringComparison.OrdinalIgnoreCase)||
     (r.Phone??"").Contains(term));
  }
  if(statusId.HasValue)
  {
   var name=statuses.FirstOrDefault(s=>s.Id==statusId)?.Name;
   if(name!=null) list=list.Where(r=>r.Status==name);
  }
  if(serviceId.HasValue)
  {
   var svc=vm.Services.FirstOrDefault(s=>s.Id==serviceId)?.Name;
   if(svc!=null) list=list.Where(r=>r.Service==svc);
  }
  vm.Rows=(vm.Tab is "archive" or "all"
    ? list.OrderByDescending(r=>r.Date).ThenByDescending(r=>r.Start)
    : list.OrderBy(r=>r.Date).ThenBy(r=>r.Start)).ToList();
  return View(vm);
 }
 [HttpPost,ValidateAntiForgeryToken]
 public async Task<IActionResult> UpdateStatus(int id,int statusId,string? comment,string? returnUrl=null)
 {
  var a=await db.Applications.Include(x=>x.Service).Include(x=>x.TimeInterval).ThenInclude(t=>t.Schedule).Include(x=>x.History).ThenInclude(h=>h.Status).FirstOrDefaultAsync(x=>x.Id==id);
  var status=await db.ApplicationStatuses.FindAsync(statusId);
  if(a==null||status==null)return NotFound();
  var uid=int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
  var emp=await db.Employees.Include(x=>x.User).SingleOrDefaultAsync(x=>x.CodeUser==uid);
  if(emp==null || a.CodeEmployee!=emp.Id || !await availability.IsActiveAsync(emp.Id))return Forbid();
  if(!EmployeeServiceRules.CanProvide(emp.Position,a.Service.Name))return Forbid();
  var current = a.History.OrderByDescending(h=>h.ChangeDate).FirstOrDefault()?.Status.Name ?? "Нова";
  if(new[]{"Скасована","Виконана","Відхилена"}.Contains(current))
  {TempData["Error"]="Завершену або скасовану заявку не можна змінювати.";return Back(id,returnUrl);}
  var allowed = current == "Нова"
      ? new[]{"В обробці", "В опрацюванні"}.Contains(status.Name)
      : new[]{"В обробці", "В опрацюванні"}.Contains(current) && new[]{"Виконана", "Відхилена"}.Contains(status.Name);
  if(!allowed){TempData["Error"]="Недопустимий перехід статусу. Нова заявка переходить в опрацювання, а з опрацювання — у виконану або відхилену.";return Back(id,returnUrl);}
  await using var tx=await db.Database.BeginTransactionAsync(System.Data.IsolationLevel.Serializable);
  // Відхилена заявка звільняє час прийому, щоб його могли обрати інші громадяни.
  if(status.Name=="Відхилена") await booking.ReleaseSlotAsync(a);
  db.ApplicationHistory.Add(new ApplicationHistory{CodeApplication=id,CodeStatus=statusId,CodeEmployee=emp.Id,Comment=string.IsNullOrWhiteSpace(comment)?null:comment.Trim()});
  await db.SaveChangesAsync();await tx.CommitAsync();TempData["Success"]="Статус заявки оновлено.";return Back(id,returnUrl);
 }
 private IActionResult Back(int id,string? returnUrl)=>!string.IsNullOrWhiteSpace(returnUrl)&&Url.IsLocalUrl(returnUrl)?Redirect(returnUrl):RedirectToAction(nameof(Details),new{id});
 public async Task<IActionResult> Details(int id){var a=await db.Applications.Include(x=>x.Citizen).ThenInclude(x=>x.User).Include(x=>x.Service).Include(x=>x.TimeInterval).ThenInclude(x=>x.Schedule).Include(x=>x.History).ThenInclude(x=>x.Status).Include(x=>x.History).ThenInclude(x=>x.Employee).FirstOrDefaultAsync(x=>x.Id==id);if(a==null)return NotFound();
 if(User.IsInRole("Працівник")) { var uid=int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!); var emp=await db.Employees.SingleOrDefaultAsync(x=>x.CodeUser==uid); if(emp==null||a.CodeEmployee!=emp.Id||!await availability.IsActiveAsync(emp.Id))return Forbid(); }
 ViewBag.Statuses=await db.ApplicationStatuses.ToListAsync();return View(a);}
}
