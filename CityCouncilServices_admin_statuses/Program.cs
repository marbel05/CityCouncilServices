using System.Security.Claims;
using CityCouncilServices.Data;
using CityCouncilServices.Models;
using CityCouncilServices.Services;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;

var builder = WebApplication.CreateBuilder(args);
builder.Services.AddControllersWithViews();
builder.Services.AddDbContext<AppDbContext>(o => o.UseSqlServer(builder.Configuration.GetConnectionString("DefaultConnection")));
builder.Services.AddScoped<IPasswordHasher<AppUser>, PasswordHasher<AppUser>>();
builder.Services.AddScoped<BookingService>();
builder.Services.AddScoped<EmployeeScheduleGenerator>();
builder.Services.AddSingleton<EmployeeAvailabilityService>();
builder.Services.AddSingleton<ServicePositionStore>();
builder.Services.AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme).AddCookie(o =>
{
    o.LoginPath = "/Account/Login"; o.AccessDeniedPath = "/Home/Denied";
    o.Cookie.Name = "CityCouncil.Auth"; o.Cookie.HttpOnly = true; o.Cookie.SameSite = SameSiteMode.Lax;
    o.ExpireTimeSpan = TimeSpan.FromHours(8); o.SlidingExpiration = true;
});
builder.Services.AddAuthorization(o =>
{
    o.AddPolicy("Citizen", p => p.RequireRole("Громадянин"));
    o.AddPolicy("Staff", p => p.RequireRole("Працівник", "Адміністратор"));
    o.AddPolicy("Admin", p => p.RequireRole("Адміністратор"));
});
builder.Services.AddAntiforgery();
var app = builder.Build();
if (!app.Environment.IsDevelopment()) { app.UseExceptionHandler("/Home/Error"); app.UseHsts(); }
app.UseHttpsRedirection(); app.UseStaticFiles(); app.UseRouting(); app.UseAuthentication(); app.UseAuthorization();
app.MapControllerRoute(name: "default", pattern: "{controller=Home}/{action=Index}/{id?}");
using (var scope = app.Services.CreateScope())
{
    var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
    var hasher = scope.ServiceProvider.GetRequiredService<IPasswordHasher<AppUser>>();
    if (app.Configuration.GetValue<bool>("Database:ApplyMigrations")) db.Database.Migrate();
    if (app.Configuration.GetValue<bool>("Database:EnsureCreated")) db.Database.EnsureCreated();
    // Посади, призначені адміністратором послугам, завантажуємо до початку формування розкладів.
    await app.Services.GetRequiredService<ServicePositionStore>().LoadAsync();
    if (db.Database.CanConnect())
    {
        await SeedData.InitializeAsync(db, hasher, app.Configuration);
        // Workflow labels are data rows in the existing lookup table; no schema changes are made.
        var workflowStatuses = new[]
        {
            ("Скасована", "Запис скасовано громадянином або адміністратором."),
            ("Потребує повторного запису", "Не знайдено вільного працівника на той самий час."),
            ("В обробці", "Працівник опрацьовує заявку.")
        };
        foreach (var item in workflowStatuses)
        {
            if (!await db.ApplicationStatuses.AnyAsync(x => x.Name == item.Item1))
                db.ApplicationStatuses.Add(new ApplicationStatus { Name = item.Item1, Description = item.Item2 });
        }
        await db.SaveChangesAsync();
        var scheduleGenerator = scope.ServiceProvider.GetRequiredService<EmployeeScheduleGenerator>();
        await scheduleGenerator.GenerateForAllEmployeesAsync();
    }
}
app.Run();
