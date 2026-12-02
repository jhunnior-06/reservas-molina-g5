using System.Data;
using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Data.Infraestructura;

namespace ReservasMolina.Data.Repositorios;

/// <summary>Reportes de supervisión: vistas sin datos personales de pasajeros.</summary>
public sealed class SupervisionRepositorio : ISupervisionRepositorio
{
    private readonly FabricaConexiones _fabrica;

    public SupervisionRepositorio(FabricaConexiones fabrica) => _fabrica = fabrica;

    public Task<IReadOnlyList<OcupacionSalida>> ListarOcupacionAsync(CancellationToken ct) =>
        Protegido.EjecutarAsync<IReadOnlyList<OcupacionSalida>>(async () =>
        {
            const string sql = """
                SELECT SalidaId, Ruta, SaleUtc, TotalAsientos, Libres, Retenidos, Separados, Confirmados, PorcentajeOcupacion
                FROM venta.v_OcupacionSalida
                WHERE SaleUtc > DATEADD(DAY, -1, SYSUTCDATETIME())
                ORDER BY SaleUtc, SalidaId;
                """;

            await using var cn = await _fabrica.AbrirDelPerfilAsync(ct);
            await using var cmd = Ejecutor.Consulta(cn, sql);

            var lista = new List<OcupacionSalida>();
            await using var r = await cmd.ExecuteReaderAsync(ct);
            while (await r.ReadAsync(ct))
            {
                lista.Add(new OcupacionSalida(
                    r.Entero("SalidaId"), r.Texto("Ruta"), r.FechaUtc("SaleUtc"), r.Entero("TotalAsientos"),
                    r.Entero("Libres"), r.Entero("Retenidos"), r.Entero("Separados"), r.Entero("Confirmados"),
                    Convert.ToDecimal(r["PorcentajeOcupacion"])));
            }
            return lista;
        });

    public Task<IReadOnlyList<EventoAuditoria>> ListarAuditoriaAsync(FiltroAuditoria filtro, CancellationToken ct) =>
        Protegido.EjecutarAsync<IReadOnlyList<EventoAuditoria>>(async () =>
        {
            const string sql = """
                SELECT TOP (1000) EventoId, ReservaId, SalidaId, Canal, Actor, FechaUtc, Accion, EstadoAnterior, EstadoNuevo
                FROM aud.v_EventosReserva
                WHERE (@SalidaId IS NULL OR SalidaId = @SalidaId)
                  AND (@Desde IS NULL OR FechaUtc >= @Desde)
                  AND (@Hasta IS NULL OR FechaUtc <  @Hasta)
                ORDER BY FechaUtc DESC, EventoId DESC;
                """;

            await using var cn = await _fabrica.AbrirDelPerfilAsync(ct);
            await using var cmd = Ejecutor.Consulta(cn, sql);
            cmd.Agregar("@SalidaId", SqlDbType.Int, filtro.SalidaId);
            cmd.Agregar("@Desde", SqlDbType.DateTime2, filtro.DesdeUtc);
            cmd.Agregar("@Hasta", SqlDbType.DateTime2, filtro.HastaUtc);

            var lista = new List<EventoAuditoria>();
            await using var r = await cmd.ExecuteReaderAsync(ct);
            while (await r.ReadAsync(ct))
            {
                lista.Add(new EventoAuditoria(
                    Convert.ToInt64(r["EventoId"]), Convert.ToInt64(r["ReservaId"]), r.Entero("SalidaId"),
                    r.Texto("Canal"), r.Texto("Actor"), r.FechaUtc("FechaUtc"), r.Texto("Accion"),
                    r.TextoONulo("EstadoAnterior"), r.Texto("EstadoNuevo")));
            }
            return lista;
        });
}
