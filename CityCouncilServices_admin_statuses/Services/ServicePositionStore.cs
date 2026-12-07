using System.Text.Json;

namespace CityCouncilServices.Services;

/// <summary>
/// Зберігає, які посади відповідають за яку послугу, у файлі App_Data/service-positions.json
/// (так само, як EmployeeAvailabilityService зберігає активність працівників) — без змін у схемі SQL.
/// Працівники «підтягуються» автоматично: це всі працівники з обраних посад.
/// </summary>
public sealed class ServicePositionStore(IWebHostEnvironment environment)
{
    private readonly SemaphoreSlim _gate = new(1, 1);

    private string FilePath
    {
        get
        {
            var folder = Path.Combine(environment.ContentRootPath, "App_Data");
            Directory.CreateDirectory(folder);
            return Path.Combine(folder, "service-positions.json");
        }
    }

    private async Task<Dictionary<string, string[]>> ReadAsync()
    {
        if (!File.Exists(FilePath)) return new();
        try
        {
            await using var stream = File.OpenRead(FilePath);
            return await JsonSerializer.DeserializeAsync<Dictionary<string, string[]>>(stream) ?? new();
        }
        catch (JsonException)
        {
            return new();
        }
    }

    private async Task WriteAsync(Dictionary<string, string[]> values)
    {
        var temp = FilePath + ".tmp";
        await File.WriteAllTextAsync(temp, JsonSerializer.Serialize(values, new JsonSerializerOptions { WriteIndented = true }));
        File.Move(temp, FilePath, true);
    }

    /// <summary>Завантажує збережені налаштування у довідник EmployeeServiceRules (викликається при старті).</summary>
    public async Task LoadAsync()
    {
        await _gate.WaitAsync();
        try { EmployeeServiceRules.ReplaceCustom(await ReadAsync()); }
        finally { _gate.Release(); }
    }

    /// <summary>Зберігає посади для послуги. oldName — попередня назва, якщо послугу перейменовано.</summary>
    public async Task SetAsync(string serviceName, IEnumerable<string> positions, string? oldName = null)
    {
        await _gate.WaitAsync();
        try
        {
            var values = await ReadAsync();
            if (!string.IsNullOrWhiteSpace(oldName))
                foreach (var key in values.Keys.Where(k => string.Equals(k.Trim(), oldName.Trim(), StringComparison.OrdinalIgnoreCase)).ToList())
                    values.Remove(key);
            foreach (var key in values.Keys.Where(k => string.Equals(k.Trim(), serviceName.Trim(), StringComparison.OrdinalIgnoreCase)).ToList())
                values.Remove(key);
            values[serviceName.Trim()] = positions.Distinct(StringComparer.OrdinalIgnoreCase).ToArray();
            await WriteAsync(values);
            EmployeeServiceRules.ReplaceCustom(values);
        }
        finally { _gate.Release(); }
    }
}
