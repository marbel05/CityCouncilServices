using System.Security.Claims;
using CityCouncilServices.Data;
using CityCouncilServices.Services;
using Microsoft.AspNetCore.Mvc;

namespace CityCouncilServices.ViewComponents;

/// <summary>Дзвіночок сповіщень у правому верхньому куті шапки (лише для громадян).</summary>
public sealed class NotificationsViewComponent(AppDbContext db) : ViewComponent
{
    public async Task<IViewComponentResult> InvokeAsync()
    {
        var user = UserClaimsPrincipal;
        if (user.Identity?.IsAuthenticated != true || !user.IsInRole("Громадянин") ||
            !int.TryParse(user.FindFirstValue(ClaimTypes.NameIdentifier), out var userId))
            return Content(string.Empty);

        var seen = NotificationService.ReadSeen(HttpContext, userId);
        var items = await NotificationService.LoadAsync(db, userId, seen, 30);
        return View(new NotificationBellVm(items.Count(x => x.IsUnread), items.Take(5).ToList()));
    }
}
