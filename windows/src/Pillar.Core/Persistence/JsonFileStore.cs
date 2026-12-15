using System.Text.Json;
using System.Text.Json.Serialization;

namespace Pillar.Core.Persistence;

/// <summary>Reads and writes one JSON file under %APPDATA%\Pillar (or a given directory). Writes are atomic.</summary>
public sealed class JsonFileStore<T> where T : class
{
    public static readonly JsonSerializerOptions Options = new()
    {
        WriteIndented = false,
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
        PropertyNameCaseInsensitive = true,
        Converters = { new JsonStringEnumConverter() },
        DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull,
    };

    private readonly string _path;

    public JsonFileStore(string name, string? directory = null)
    {
        var baseDir = directory ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Pillar");
        _path = Path.Combine(baseDir, name);
    }

    public string FilePath => _path;

    /// <summary>Returns null when the file is missing or corrupt.</summary>
    public T? Load()
    {
        try { return JsonSerializer.Deserialize<T>(File.ReadAllText(_path), Options); }
        catch (Exception e) when (e is IOException or JsonException or UnauthorizedAccessException) { return null; }
    }

    public void Save(T value)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(_path)!);
        var temp = _path + ".tmp";
        File.WriteAllText(temp, JsonSerializer.Serialize(value, Options));
        File.Move(temp, _path, overwrite: true);
    }

    public void Delete() { try { File.Delete(_path); } catch (IOException) { } }
}
