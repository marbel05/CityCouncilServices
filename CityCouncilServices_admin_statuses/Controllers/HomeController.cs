using Microsoft.AspNetCore.Mvc;
using CityCouncilServices.Data;
using Microsoft.EntityFrameworkCore;
namespace CityCouncilServices.Controllers;
public class HomeController(AppDbContext db):Controller
{
 public async Task<IActionResult> Index(){ViewBag.Services=await db.AdministrativeServices.CountAsync(x=>x.IsActive);ViewBag.Applications=await db.Applications.CountAsync();return View();}
 public IActionResult Denied()=>View(); public IActionResult Error()=>View();
}
