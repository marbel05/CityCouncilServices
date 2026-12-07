using System.ComponentModel.DataAnnotations;
namespace CityCouncilServices.Models;

public class Role { public int Id {get;set;} [Required,MaxLength(50)] public string Name {get;set;}=""; [MaxLength(500)] public string? Description {get;set;} public List<AppUser> Users {get;set;}=[]; }

public class AppUser
{
 public int Id {get;set;}
 [Required,MaxLength(50)] public string Login {get;set;}="";
 [Required,EmailAddress,MaxLength(100)] public string Email {get;set;}="";
 [Required,MaxLength(255)] public string PasswordHash {get;set;}="";
 public int CodeRole {get;set;} public Role Role {get;set;}=null!;
 [Required,MaxLength(150)] public string FullName {get;set;}="";
 public DateTime? DateOfBirth {get;set;}
 [MaxLength(100)] public string? PassportData {get;set;}
 [MaxLength(10)] public string? TaxNumber {get;set;}
 [MaxLength(20)] public string? Phone {get;set;}
 [MaxLength(250)] public string? Address {get;set;}
 public Employee? Employee {get;set;} public Citizen? Citizen {get;set;}
}
public class Employee { public int Id {get;set;} public int CodeUser {get;set;} public AppUser User {get;set;}=null!; [Required,MaxLength(100)] public string Position {get;set;}=""; public List<Schedule> Schedules {get;set;}=[]; }
public class Citizen { public int Id {get;set;} public int CodeUser {get;set;} public AppUser User {get;set;}=null!; public bool IsPrivileged {get;set;} [MaxLength(100)] public string? PrivilegeCategory {get;set;} public List<Application> Applications {get;set;}=[]; }
public class AdministrativeService { public int Id {get;set;} [Required,MaxLength(150)] public string Name {get;set;}=""; [MaxLength(1000)] public string? Description {get;set;} [MaxLength(1000)] public string? Requirements {get;set;} public bool IsActive {get;set;}=true; public List<Schedule> Schedules {get;set;}=[]; }
public class Schedule { public int Id {get;set;} public int CodeEmployee {get;set;} public Employee Employee {get;set;}=null!; public int CodeService {get;set;} public AdministrativeService Service {get;set;}=null!; public DateTime ScheduleDate {get;set;} public TimeSpan StartTime {get;set;} public TimeSpan EndTime {get;set;} public List<TimeInterval> Intervals {get;set;}=[]; }
public class TimeInterval { public int Id {get;set;} public int CodeSchedule {get;set;} public Schedule Schedule {get;set;}=null!; public TimeSpan StartTime {get;set;} public TimeSpan EndTime {get;set;} public bool IsAvailable {get;set;}=true; public Application? Application {get;set;} }
public class ApplicationStatus { public int Id {get;set;} [Required,MaxLength(50)] public string Name {get;set;}=""; [MaxLength(300)] public string? Description {get;set;} public List<ApplicationHistory> History {get;set;}=[]; }
public class Application { public int Id {get;set;} public int CodeCitizen {get;set;} public Citizen Citizen {get;set;}=null!; public int? CodeEmployee {get;set;} public Employee? Employee {get;set;} public int CodeService {get;set;} public AdministrativeService Service {get;set;}=null!; public int CodeTimeInterval {get;set;} public TimeInterval TimeInterval {get;set;}=null!; public DateTime SubmissionDate {get;set;}=DateTime.Now; [MaxLength(1000)] public string? Description {get;set;} public List<ApplicationHistory> History {get;set;}=[]; }
public class ApplicationHistory { public int Id {get;set;} public int CodeApplication {get;set;} public Application Application {get;set;}=null!; public int CodeStatus {get;set;} public ApplicationStatus Status {get;set;}=null!; public int? CodeEmployee {get;set;} public Employee? Employee {get;set;} public DateTime ChangeDate {get;set;}=DateTime.Now; [MaxLength(1000)] public string? Comment {get;set;} }
