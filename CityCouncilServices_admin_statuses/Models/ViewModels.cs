using System.ComponentModel.DataAnnotations;
using System.Text.RegularExpressions;
namespace CityCouncilServices.Models;
public class RegisterVm
{
 [Required,MaxLength(50)] public string Login{get;set;}="";
 [Required,EmailAddress,MaxLength(100)] public string Email{get;set;}="";
 [Required,MinLength(8),DataType(DataType.Password)] public string Password{get;set;}="";
 [Required,Compare(nameof(Password)),DataType(DataType.Password),Display(Name="Повторіть пароль")] public string ConfirmPassword{get;set;}="";
 [Required,MaxLength(150),Display(Name="ПІБ")] public string FullName{get;set;}="";
 [Required,DataType(DataType.Date)] public DateTime DateOfBirth{get;set;}
 [Required,RegularExpression(@"^\d{10}$",ErrorMessage="Ідентифікаційний код має містити 10 цифр.")] public string TaxNumber{get;set;}="";
 [Required] public string PassportType{get;set;}="ID";
 [Required,MaxLength(20)] public string PassportNumber{get;set;}="";
 [MaxLength(250)] public string? Address{get;set;}
 [MaxLength(20)] public string? Phone{get;set;}
}
public class LoginVm { [Required] public string Login{get;set;}=""; [Required,DataType(DataType.Password)] public string Password{get;set;}=""; [Display(Name="Запам’ятати мене")] public bool RememberMe{get;set;} }
public class CreateScheduleVm { public int EmployeeId{get;set;} public int ServiceId{get;set;} [DataType(DataType.Date)] public DateTime Date{get;set;}=DateTime.Today.AddDays(1); [DataType(DataType.Time)] public TimeSpan Start{get;set;}=new(9,0,0); [DataType(DataType.Time)] public TimeSpan End{get;set;}=new(17,0,0); public int DurationMinutes{get;set;}=30; }
public class EmployeeCreateVm
{
 [Required,MaxLength(50)] public string Login{get;set;}="";
 [Required,EmailAddress,MaxLength(100)] public string Email{get;set;}="";
 [Required,MinLength(8)] public string Password{get;set;}="";
 [Required,MaxLength(150)] public string FullName{get;set;}="";
 [Required,DataType(DataType.Date)] public DateTime DateOfBirth{get;set;}
 [Required,RegularExpression(@"^\d{10}$",ErrorMessage="Ідентифікаційний код має містити 10 цифр.")] public string TaxNumber{get;set;}="";
 [Required] public string PassportType{get;set;}="ID";
 [Required,MaxLength(20)] public string PassportNumber{get;set;}="";
 [Required,MaxLength(100)] public string Position{get;set;}="";
 [MaxLength(20)] public string? Phone{get;set;}
}
public class EmployeeAbsenceVm { [Required] public int EmployeeId{get;set;} [Required,DataType(DataType.Date)] public DateTime Date{get;set;} }
/// <summary>Працівник, чия посада не збігається з жодною посадою довідника (не отримує послуг і графіків).</summary>
public record UnmatchedEmployee(int Id, string Name, string Position);
/// <summary>Активний запис, що займає час працівника (для відображення «Зайнятий» у розкладі).</summary>
public record EmployeeBooking(int ApplicationId, int EmployeeId, DateTime Date, TimeSpan Start, TimeSpan End, string Citizen, string Service, string Status);

/// <summary>Рядок робочого кабінету працівника: один запис громадянина на прийом.</summary>
public record CabinetRow(
    int ApplicationId, string Citizen, string? Phone, string? Privilege, string Service,
    DateTime Date, TimeSpan Start, TimeSpan End, string Status, string? Description, bool IsActive, string Login = "");

/// <summary>Модель сторінки «Робочий кабінет».</summary>
public class StaffCabinetVm
{
    public string EmployeeName { get; set; } = "";
    public string Position { get; set; } = "";
    public bool IsAdmin { get; set; }
    public string Tab { get; set; } = "current";
    public string? Q { get; set; }
    public int? StatusId { get; set; }
    public int? ServiceId { get; set; }
    public int TodayCount { get; set; }
    public int CurrentCount { get; set; }
    public int NewCount { get; set; }
    public int InProgressCount { get; set; }
    public int ArchiveCount { get; set; }
    public List<CabinetRow> Rows { get; set; } = [];
    public List<ApplicationStatus> Statuses { get; set; } = [];
    public List<AdministrativeService> Services { get; set; } = [];
    public Dictionary<string, int> StatusIds { get; set; } = [];
}
