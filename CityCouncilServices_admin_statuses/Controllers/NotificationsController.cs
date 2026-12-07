using System.Security.Claims;
using CityCouncilServices.Data;
using CityCouncilServices.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CityCouncilServices.Controllers;

/// <summary>Сповіщення громадянина (дзвіночок у правому верхньому куті та повна сторінка).</summary>
[Authorize(Policy = "Citizen")]
public class NotificationsController(AppDbContext db) : Controller
{
    private int CurrentUserId => int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);

    public async Task<IActionResult> Index()
    {
        var seen = NotificationService.ReadSeen(HttpContext, CurrentUserId);
        var items = await NotificationService.LoadAsync(db, CurrentUserId, seen);
        // Нові сповіщення підсвічуються лише під час цього перегляду, далі вони вважаються прочитаними.
        NotificationService.MarkSeen(HttpContext, CurrentUserId);
        return View(items);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public IActionResult MarkAllRead(string? returnUrl)
    {
        NotificationService.MarkSeen(HttpContext, CurrentUserId);
        if (!string.IsNullOrWhiteSpace(returnUrl) && Url.IsLocalUrl(returnUrl)) return Redirect(returnUrl);
        return RedirectToAction(nameof(Index));
    }
}
