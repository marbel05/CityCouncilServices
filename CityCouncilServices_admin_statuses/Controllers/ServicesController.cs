using CityCouncilServices.Data;using Microsoft.AspNetCore.Mvc;using Microsoft.EntityFrameworkCore;
namespace CityCouncilServices.Controllers;
public class ServicesController(AppDbContext db):Controller
{ public async Task<IActionResult> Index()=>View(await db.AdministrativeServices.Where(x=>x.IsActive).OrderBy(x=>x.Name).ToListAsync()); public async Task<IActionResult> Details(int id){var s=await db.AdministrativeServices.FirstOrDefaultAsync(x=>x.Id==id&&x.IsActive);return s==null?NotFound():View(s);} }
