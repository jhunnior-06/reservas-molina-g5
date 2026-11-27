namespace ReservasMolina.Core.Modelos;

/// <summary>Resultado de una sesión (conexión independiente) dentro de un escenario del laboratorio.</summary>
public sealed record ResultadoSesionLab(
    string Sesion,
    int Spid,
    string Detalle,
    string Resultado,
    long? ReservaId,
    int? Error,
    string? Mensaje,
    DateTime InicioUtc,
    DateTime FinUtc)
{
    public int DuracionMs => (int)Math.Round((FinUtc - InicioUtc).TotalMilliseconds);
}

/// <summary>Resultado completo de un escenario de concurrencia.</summary>
public sealed record ResultadoEscenario(
    string Titulo,
    string QueSeHizo,
    IReadOnlyList<ResultadoSesionLab> Sesiones,
    string Conclusion);
