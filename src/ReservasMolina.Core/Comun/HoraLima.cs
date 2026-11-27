namespace ReservasMolina.Core.Comun;

/// <summary>
/// La base guarda las fechas en UTC y la interfaz las muestra en hora de Lima.
/// Perú usa UTC−5 todo el año (sin horario de verano), por eso basta un desfase fijo.
/// </summary>
public static class HoraLima
{
    public static readonly TimeSpan Desfase = TimeSpan.FromHours(-5);

    public static DateTime DesdeUtc(DateTime utc) => DateTime.SpecifyKind(utc, DateTimeKind.Unspecified) + Desfase;

    public static DateTime AUtc(DateTime lima) => DateTime.SpecifyKind(lima - Desfase, DateTimeKind.Utc);

    /// <summary>Intervalo UTC [desde, hasta) que corresponde a un día calendario en Lima.</summary>
    public static (DateTime DesdeUtc, DateTime HastaUtc) DiaEnUtc(DateOnly dia)
    {
        var desde = AUtc(dia.ToDateTime(TimeOnly.MinValue));
        return (desde, desde.AddDays(1));
    }

    public static string Formatear(DateTime utc) => DesdeUtc(utc).ToString("dd/MM/yyyy HH:mm");
}
