using System.Globalization;
using System.Text;
using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Comun;
using ReservasMolina.Core.Modelos;

namespace ReservasMolina.Core.Servicios;

/// <summary>Reportes para el perfil de Supervisión: ocupación por salida y auditoría.</summary>
public sealed class SupervisionService
{
    private readonly ISupervisionRepositorio _supervision;

    public SupervisionService(ISupervisionRepositorio supervision) => _supervision = supervision;

    public Task<IReadOnlyList<OcupacionSalida>> ListarOcupacionAsync(CancellationToken ct = default) =>
        _supervision.ListarOcupacionAsync(ct);

    public Task<IReadOnlyList<EventoAuditoria>> ListarAuditoriaAsync(FiltroAuditoria filtro, CancellationToken ct = default) =>
        _supervision.ListarAuditoriaAsync(filtro, ct);

    /// <summary>CSV separado por punto y coma, en UTF-8 con BOM, para abrirlo directamente en Excel en español.</summary>
    public static byte[] GenerarCsvAuditoria(IEnumerable<EventoAuditoria> eventos)
    {
        var sb = new StringBuilder();
        sb.AppendLine("EventoId;ReservaId;SalidaId;Canal;Actor;FechaHoraLima;Accion;EstadoAnterior;EstadoNuevo");

        foreach (var e in eventos)
        {
            sb.Append(e.EventoId.ToString(CultureInfo.InvariantCulture)).Append(';')
              .Append(e.ReservaId.ToString(CultureInfo.InvariantCulture)).Append(';')
              .Append(e.SalidaId.ToString(CultureInfo.InvariantCulture)).Append(';')
              .Append(Escapar(e.Canal)).Append(';')
              .Append(Escapar(e.Actor)).Append(';')
              .Append(HoraLima.DesdeUtc(e.FechaUtc).ToString("yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture)).Append(';')
              .Append(Escapar(e.Accion)).Append(';')
              .Append(Escapar(e.EstadoAnterior)).Append(';')
              .Append(Escapar(e.EstadoNuevo))
              .AppendLine();
        }

        var preambulo = Encoding.UTF8.GetPreamble();
        var contenido = Encoding.UTF8.GetBytes(sb.ToString());
        return [.. preambulo, .. contenido];
    }

    private static string Escapar(string? valor)
    {
        if (string.IsNullOrEmpty(valor)) return string.Empty;

        // Evita la inyección de fórmulas al abrir el archivo en Excel.
        if (valor[0] is '=' or '+' or '-' or '@') valor = "'" + valor;

        return valor.IndexOfAny([';', '"', '\n', '\r']) >= 0
            ? "\"" + valor.Replace("\"", "\"\"") + "\""
            : valor;
    }
}
