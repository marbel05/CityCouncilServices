namespace CityCouncilServices.Services;

/// <summary>Єдиний довідник посад і точне зіставлення всіх стандартних послуг із посадою.</summary>
public static class EmployeeServiceRules
{
    public const string ResidenceRegistrar = "Фахівець з реєстрації місця проживання";
    public const string PropertyRegistrar = "Державний реєстратор речових прав на нерухоме майно";
    public const string SocialProtection = "Фахівець із соціального захисту населення";
    public const string BusinessRegistrar = "Державний реєстратор юридичних осіб та ФОП";
    public const string CnapAdministrator = "Адміністратор ЦНАП (загальні послуги та консультації)";

    public static IReadOnlyList<string> Positions { get; } =
        [ ResidenceRegistrar, PropertyRegistrar, SocialProtection, BusinessRegistrar, CnapAdministrator ];

    // Ключі нормалізовані; кожна стандартна послуга належить рівно одній посаді.
    private static readonly IReadOnlyDictionary<string, string> ServicePositions =
        new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
        {
            ["Реєстрація місця проживання"] = ResidenceRegistrar,
            ["Видача витягу з реєстру територіальної громади"] = ResidenceRegistrar,
            ["Надання витягу з реєстру громади"] = ResidenceRegistrar,
            ["Реєстрація місця перебування"] = ResidenceRegistrar,
            ["Зняття з реєстрації місця проживання"] = ResidenceRegistrar,

            ["Державна реєстрація права власності на нерухоме майно"] = PropertyRegistrar,
            ["Видача витягу з Державного реєстру речових прав на нерухоме майно"] = PropertyRegistrar,
            ["Державна реєстрація обтяжень речових прав на нерухоме майно"] = PropertyRegistrar,
            ["Виправлення помилок у Державному реєстрі речових прав"] = PropertyRegistrar,

            ["Оформлення житлової субсидії"] = SocialProtection,
            ["Призначення державної соціальної допомоги малозабезпеченим сім’ям"] = SocialProtection,
            ["Призначення допомоги при народженні дитини"] = SocialProtection,
            ["Видача посвідчення батькам багатодітної сім’ї"] = SocialProtection,

            ["Державна реєстрація створення юридичної особи"] = BusinessRegistrar,
            ["Державна реєстрація фізичної особи-підприємця"] = BusinessRegistrar,
            ["Державна реєстрація змін до відомостей про юридичну особу"] = BusinessRegistrar,
            ["Державна реєстрація змін до відомостей про ФОП"] = BusinessRegistrar,
            ["Державна реєстрація припинення підприємницької діяльності ФОП"] = BusinessRegistrar,

            ["Видача довідки про склад сім’ї"] = CnapAdministrator,
            ["Оформлення паспорта громадянина України для виїзду за кордон"] = CnapAdministrator,
            ["Оформлення паспорта громадянина України у формі ID-картки"] = CnapAdministrator
        };

    public static bool IsSupportedPosition(string? position) => CanonicalPosition(position) != null;

    /// <summary>
    /// Повертає назву посади з довідника, якщо текст збігається з нею з точністю до регістру, зайвих пробілів
    /// (зокрема нерозривних) і апострофів; інакше null.
    /// </summary>
    public static string? CanonicalPosition(string? position)
    {
        if (string.IsNullOrWhiteSpace(position)) return null;
        var key = Normalize(position);
        return Positions.FirstOrDefault(x => Normalize(x) == key);
    }

    // Налаштування адміністратора (послуга → посади). Мають пріоритет над стандартним каталогом.
    // Зберігаються у App_Data/service-positions.json (див. ServicePositionStore), схема SQL не змінюється.
    private static readonly object CustomGate = new();
    private static Dictionary<string, List<string>> _custom = new(StringComparer.OrdinalIgnoreCase);

    public static void ReplaceCustom(IDictionary<string, string[]> map)
    {
        var fresh = new Dictionary<string, List<string>>(StringComparer.OrdinalIgnoreCase);
        foreach (var pair in map)
        {
            var list = pair.Value.Where(IsSupportedPosition).Select(NormalizePosition)
                .Distinct(StringComparer.OrdinalIgnoreCase).ToList();
            if (list.Count > 0) fresh[Normalize(pair.Key)] = list;
        }
        lock (CustomGate) _custom = fresh;
    }

    public static void SetCustom(string serviceName, IEnumerable<string> positions)
    {
        var list = positions.Where(IsSupportedPosition).Select(NormalizePosition)
            .Distinct(StringComparer.OrdinalIgnoreCase).ToList();
        lock (CustomGate)
        {
            var next = new Dictionary<string, List<string>>(_custom, StringComparer.OrdinalIgnoreCase);
            if (list.Count == 0) next.Remove(Normalize(serviceName)); else next[Normalize(serviceName)] = list;
            _custom = next;
        }
    }

    public static string? GetPositionForService(string serviceName) => GetAllowedPositions(serviceName).FirstOrDefault();

    public static bool CanProvide(string position, string serviceName) =>
        IsSupportedPosition(position) &&
        GetAllowedPositions(serviceName).Contains(NormalizePosition(position), StringComparer.OrdinalIgnoreCase);

    public static IReadOnlyList<string> GetAllowedPositions(string serviceName)
    {
        var key = Normalize(serviceName);
        lock (CustomGate)
            if (_custom.TryGetValue(key, out var custom) && custom.Count > 0) return custom.ToList();

        foreach (var pair in ServicePositions)
            if (Normalize(pair.Key) == key) return new[] { pair.Value };
        return Array.Empty<string>();
    }

    private static string NormalizePosition(string position) => CanonicalPosition(position) ?? position.Trim();

    private static string Normalize(string value) =>
        System.Text.RegularExpressions.Regex.Replace(value.Trim().ToLowerInvariant(), @"\s+", " ")
            .Replace('’', '\'').Replace('ʼ', '\'').Replace('ё', 'е');
}
