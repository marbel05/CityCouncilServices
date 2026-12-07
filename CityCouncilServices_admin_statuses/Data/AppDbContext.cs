using CityCouncilServices.Models;
using Microsoft.EntityFrameworkCore;
namespace CityCouncilServices.Data;
public class AppDbContext(DbContextOptions<AppDbContext> options) : DbContext(options)
{
 public DbSet<Role> Roles=>Set<Role>(); public DbSet<AppUser> Users=>Set<AppUser>(); public DbSet<Employee> Employees=>Set<Employee>(); public DbSet<Citizen> Citizens=>Set<Citizen>(); public DbSet<AdministrativeService> AdministrativeServices=>Set<AdministrativeService>(); public DbSet<Schedule> Schedules=>Set<Schedule>(); public DbSet<TimeInterval> TimeIntervals=>Set<TimeInterval>(); public DbSet<ApplicationStatus> ApplicationStatuses=>Set<ApplicationStatus>(); public DbSet<Application> Applications=>Set<Application>(); public DbSet<ApplicationHistory> ApplicationHistory=>Set<ApplicationHistory>();
 protected override void OnModelCreating(ModelBuilder b)
 {
  b.Entity<Role>().ToTable("Roles");
  b.Entity<AppUser>().ToTable("Users");
  b.Entity<AppUser>().Property(x=>x.CodeRole).HasColumnName("Code_role");
  b.Entity<AppUser>().Property(x=>x.PasswordHash).HasColumnName("Password_hash");
  b.Entity<AppUser>().Property(x=>x.FullName).HasColumnName("Full_name");
  b.Entity<AppUser>().Property(x=>x.DateOfBirth).HasColumnName("Date_of_birth").HasColumnType("date");
  b.Entity<AppUser>().Property(x=>x.PassportData).HasColumnName("Passport_data");
  b.Entity<AppUser>().Property(x=>x.TaxNumber).HasColumnName("Tax_number");
  b.Entity<AppUser>().Property(x=>x.Address).HasColumnName("Address");
  b.Entity<AppUser>().HasIndex(x=>x.Login).IsUnique(); b.Entity<AppUser>().HasIndex(x=>x.Email).IsUnique();
  b.Entity<AppUser>().HasOne(x=>x.Role).WithMany(x=>x.Users).HasForeignKey(x=>x.CodeRole);

  b.Entity<Employee>().ToTable("Employees");
  b.Entity<Employee>().Property(x=>x.CodeUser).HasColumnName("Code_user");
  b.Entity<Employee>().HasIndex(x=>x.CodeUser).IsUnique();
  b.Entity<Employee>().HasOne(x=>x.User).WithOne(x=>x.Employee).HasForeignKey<Employee>(x=>x.CodeUser).OnDelete(DeleteBehavior.Cascade);

  b.Entity<Citizen>().ToTable("Citizens");
  b.Entity<Citizen>().Property(x=>x.CodeUser).HasColumnName("Code_user");
  b.Entity<Citizen>().Property(x=>x.IsPrivileged).HasColumnName("Is_privileged");
  b.Entity<Citizen>().Property(x=>x.PrivilegeCategory).HasColumnName("Privilege_category");
  b.Entity<Citizen>().HasIndex(x=>x.CodeUser).IsUnique();
  b.Entity<Citizen>().HasOne(x=>x.User).WithOne(x=>x.Citizen).HasForeignKey<Citizen>(x=>x.CodeUser).OnDelete(DeleteBehavior.Cascade);

  b.Entity<AdministrativeService>().ToTable("AdministrativeServices");
  b.Entity<AdministrativeService>().Property(x=>x.IsActive).HasColumnName("Is_active");
  b.Entity<Schedule>().ToTable("Schedules");
  b.Entity<Schedule>().Property(x=>x.CodeEmployee).HasColumnName("Code_employee"); b.Entity<Schedule>().Property(x=>x.CodeService).HasColumnName("Code_service"); b.Entity<Schedule>().Property(x=>x.ScheduleDate).HasColumnName("Schedule_date").HasColumnType("date"); b.Entity<Schedule>().Property(x=>x.StartTime).HasColumnName("Start_time"); b.Entity<Schedule>().Property(x=>x.EndTime).HasColumnName("End_time");
  b.Entity<Schedule>().HasOne(x=>x.Employee).WithMany(x=>x.Schedules).HasForeignKey(x=>x.CodeEmployee); b.Entity<Schedule>().HasOne(x=>x.Service).WithMany(x=>x.Schedules).HasForeignKey(x=>x.CodeService);
  b.Entity<TimeInterval>().ToTable("TimeIntervals"); b.Entity<TimeInterval>().Property(x=>x.CodeSchedule).HasColumnName("Code_schedule"); b.Entity<TimeInterval>().Property(x=>x.StartTime).HasColumnName("Start_time"); b.Entity<TimeInterval>().Property(x=>x.EndTime).HasColumnName("End_time"); b.Entity<TimeInterval>().Property(x=>x.IsAvailable).HasColumnName("Is_available"); b.Entity<TimeInterval>().HasOne(x=>x.Schedule).WithMany(x=>x.Intervals).HasForeignKey(x=>x.CodeSchedule);
  b.Entity<ApplicationStatus>().ToTable("ApplicationStatuses");
  b.Entity<Application>().ToTable("Applications").HasIndex(x=>x.CodeTimeInterval).IsUnique();
  b.Entity<Application>().Property(x=>x.CodeCitizen).HasColumnName("Code_citizen"); b.Entity<Application>().Property(x=>x.CodeEmployee).HasColumnName("Code_employee"); b.Entity<Application>().Property(x=>x.CodeService).HasColumnName("Code_service"); b.Entity<Application>().Property(x=>x.CodeTimeInterval).HasColumnName("Code_time_interval"); b.Entity<Application>().Property(x=>x.SubmissionDate).HasColumnName("Submission_date").HasDefaultValueSql("SYSDATETIME()");
  b.Entity<Application>().HasOne(x=>x.Citizen).WithMany(x=>x.Applications).HasForeignKey(x=>x.CodeCitizen); b.Entity<Application>().HasOne(x=>x.Employee).WithMany().HasForeignKey(x=>x.CodeEmployee).OnDelete(DeleteBehavior.NoAction); b.Entity<Application>().HasOne(x=>x.Service).WithMany().HasForeignKey(x=>x.CodeService); b.Entity<Application>().HasOne(x=>x.TimeInterval).WithOne(x=>x.Application).HasForeignKey<Application>(x=>x.CodeTimeInterval);
  b.Entity<ApplicationHistory>().ToTable("ApplicationHistory"); b.Entity<ApplicationHistory>().Property(x=>x.CodeApplication).HasColumnName("Code_application"); b.Entity<ApplicationHistory>().Property(x=>x.CodeStatus).HasColumnName("Code_status"); b.Entity<ApplicationHistory>().Property(x=>x.CodeEmployee).HasColumnName("Code_employee"); b.Entity<ApplicationHistory>().Property(x=>x.ChangeDate).HasColumnName("Change_date").HasDefaultValueSql("SYSDATETIME()");
  b.Entity<ApplicationHistory>().HasOne(x=>x.Application).WithMany(x=>x.History).HasForeignKey(x=>x.CodeApplication); b.Entity<ApplicationHistory>().HasOne(x=>x.Status).WithMany(x=>x.History).HasForeignKey(x=>x.CodeStatus); b.Entity<ApplicationHistory>().HasOne(x=>x.Employee).WithMany().HasForeignKey(x=>x.CodeEmployee).OnDelete(DeleteBehavior.NoAction);
 }
}
