using System.Text.Json;

namespace CityCouncilServices.Services;

/// <summary>Зберігає активність працівників у файлі застосунку, не змінюючи схему SQL.</summary>
public sealed class EmployeeAvailabilityService(IWebHostEnvironment environment)
{
    private readonly SemaphoreSlim _gate = new(1, 1);
    private string FilePath
    {
        get
        {
            var folder = Path.Combine(environment.ContentRootPath, "App_Data");
            Directory.CreateDirectory(folder);
            return Path.Combine(folder, "employee-status.json");
        }
    }

    private async Task<Dictionary<int, bool>> ReadAsync()
    {
        if (!File.Exists(FilePath)) return new();
        await using var stream = File.OpenRead(FilePath);
        return await JsonSerializer.DeserializeAsync<Dictionary<int, bool>>(stream) ?? new();
    }

    public async Task<bool> IsActiveAsync(int employeeId)
    {
        await _gate.WaitAsync();
        try
        {
            var values = await ReadAsync();
            return !values.TryGetValue(employeeId, out var active) || active;
        }
        finally { _gate.Release(); }
    }

    public async Task<IReadOnlyDictionary<int, bool>> GetAllAsync()
    {
        await _gate.WaitAsync();
        try { return await ReadAsync(); }
        finally { _gate.Release(); }
    }

    public async Task SetActiveAsync(int employeeId, bool active)
    {
        await _gate.WaitAsync();
        try
        {
            var values = await ReadAsync();
            values[employeeId] = active;
            var temp = FilePath + ".tmp";
            await File.WriteAllTextAsync(temp, JsonSerializer.Serialize(values, new JsonSerializerOptions { WriteIndented = true }));
            File.Move(temp, FilePath, true);
        }
        finally { _gate.Release(); }
    }
}
