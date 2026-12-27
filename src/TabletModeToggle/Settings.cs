using System;
using System.IO;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace TabletModeToggle;

internal enum Mode { Auto, Desktop }

internal sealed class Settings
{
    [JsonConverter(typeof(JsonStringEnumConverter))]
    public Mode Mode { get; set; } = Mode.Auto;
    public string Hotkey { get; set; } = "Ctrl+Win+T";

    private static readonly string Dir =
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "TabletModeToggle");
    private static readonly string FilePath = Path.Combine(Dir, "settings.json");

    public static bool Exists => File.Exists(FilePath);

    public static Settings Load()
    {
        try { return JsonSerializer.Deserialize<Settings>(File.ReadAllText(FilePath)) ?? new Settings(); }
        catch { return new Settings(); }
    }

    public void Save()
    {
        try
        {
            Directory.CreateDirectory(Dir);
            File.WriteAllText(FilePath, JsonSerializer.Serialize(this, new JsonSerializerOptions { WriteIndented = true }));
        }
        catch { /* settings are a convenience; never crash over them */ }
    }
}
