using System.Security.Claims;
using CityCouncilServices.Data;
using CityCouncilServices.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace CityCouncilServices.Controllers;

[Authorize(Policy = "Citizen")]
public class CitizenCabinetController(AppDbContext db) : Controller
{
    // Значення короткі, щоб декілька пільг можна було зберігати
    // у наявному полі Citizens.Privilege_category (nvarchar(100)).
    private static readonly string[] AvailablePrivileges =
    [
        "Особа з інвалідністю",
        "УБД",
        "Багатодітна сім'я",
        "ВПО",
        "Пенсіонер",
        "Чорнобильська пільга",
        "Ветеран праці",
        "Малозабезпечена сім'я"
    ];

    [HttpGet]
    public async Task<IActionResult> Index()
    {
        var userId = int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
        var citizen = await db.Citizens.Include(x => x.User).SingleOrDefaultAsync(x => x.CodeUser == userId);
        if (citizen == null) return NotFound();

        ViewBag.AvailablePrivileges = AvailablePrivileges;
        ViewBag.SelectedPrivileges = ParsePrivileges(citizen.PrivilegeCategory);
        return View(citizen);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> SavePrivileges(string[]? categories)
    {
        var userId = int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
        var citizen = await db.Citizens.SingleOrDefaultAsync(x => x.CodeUser == userId);
        if (citizen == null) return NotFound();

        var selected = (categories ?? [])
            .Where(x => AvailablePrivileges.Contains(x, StringComparer.Ordinal))
            .Distinct(StringComparer.Ordinal)
            .ToArray();
        var value = string.Join("; ", selected);

        if (value.Length > 100)
        {
            TempData["Error"] = "Обраний перелік пільг завеликий. Залиште лише актуальні категорії.";
            return RedirectToAction(nameof(Index));
        }

        citizen.PrivilegeCategory = string.IsNullOrWhiteSpace(value) ? null : value;
        citizen.IsPrivileged = selected.Length > 0;
        await db.SaveChangesAsync();

        TempData["Success"] = selected.Length == 0
            ? "Інформацію про пільги очищено."
            : "Інформацію про пільги успішно збережено.";
        return RedirectToAction(nameof(Index));
    }

    private static HashSet<string> ParsePrivileges(string? value) =>
        (value ?? string.Empty)
        .Split(';', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
        .ToHashSet(StringComparer.Ordinal);
}
