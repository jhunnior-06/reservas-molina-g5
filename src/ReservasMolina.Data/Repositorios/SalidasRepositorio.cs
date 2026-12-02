using System.Data;
using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Comun;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Data.Infraestructura;

namespace ReservasMolina.Data.Repositorios;

/// <summary>Lee salidas y el mapa de asientos desde la vista venta.v_DisponibilidadSalida.</summary>
public sealed class SalidasRepositorio : ISalidasRepositorio
{
    private readonly FabricaConexiones _fabrica;

    public SalidasRepositorio(FabricaConexiones fabrica) => _fabrica = fabrica;

    public Task<IReadOnlyList<SalidaResumen>> ListarAsync(DateOnly? fechaLima, CancellationToken ct) =>
        Protegido.EjecutarAsync<IReadOnlyList<SalidaResumen>>(async () =>
        {
            const string sql = """
                SELECT  SalidaId, Ruta, SaleUtc, EstadoSalida,
                        COUNT(*) AS TotalAsientos,
                        SUM(CASE WHEN EstadoAsiento = 'LIBRE'      THEN 1 ELSE 0 END) AS Libres,
                        SUM(CASE WHEN EstadoAsiento = 'RETENIDO'   THEN 1 ELSE 0 END) AS Retenidos,
                        SUM(CASE WHEN EstadoAsiento = 'SEPARADO'   THEN 1 ELSE 0 END) AS Separados,
                        SUM(CASE WHEN EstadoAsiento = 'CONFIRMADO' THEN 1 ELSE 0 END) AS Confirmados,
                        MIN(Precio) AS PrecioDesde
                FROM venta.v_DisponibilidadSalida
                WHERE SaleUtc > SYSUTCDATETIME()
                  AND (@Desde IS NULL OR (SaleUtc >= @Desde AND SaleUtc < @Hasta))
                GROUP BY SalidaId, Ruta, SaleUtc, EstadoSalida
                ORDER BY SaleUtc, SalidaId;
                """;

            DateTime? desde = null, hasta = null;
            if (fechaLima is { } dia)
            {
                var intervalo = HoraLima.DiaEnUtc(dia);
                desde = intervalo.DesdeUtc;
                hasta = intervalo.HastaUtc;
            }

            await using var cn = await _fabrica.AbrirDelPerfilAsync(ct);
            await using var cmd = Ejecutor.Consulta(cn, sql);
            cmd.Agregar("@Desde", SqlDbType.DateTime2, desde);
            cmd.Agregar("@Hasta", SqlDbType.DateTime2, hasta);

            var lista = new List<SalidaResumen>();
            await using var r = await cmd.ExecuteReaderAsync(ct);
            while (await r.ReadAsync(ct))
            {
                lista.Add(new SalidaResumen(
                    r.Entero("SalidaId"), r.Texto("Ruta"), r.FechaUtc("SaleUtc"), r.Texto("EstadoSalida"),
                    r.Entero("TotalAsientos"), r.Entero("Libres"), r.Entero("Retenidos"), r.Entero("Separados"),
                    r.Entero("Confirmados"), r.Monto("PrecioDesde")));
            }
            return lista;
        });

    public Task<MapaSalida?> ObtenerMapaAsync(int salidaId, CancellationToken ct) =>
        Protegido.EjecutarAsync<MapaSalida?>(async () =>
        {
            const string sql = """
                SELECT SalidaId, Ruta, SaleUtc, EstadoSalida, NumeroAsiento, Piso, Tipo, Precio, EstadoAsiento, VenceUtc
                FROM venta.v_DisponibilidadSalida
                WHERE SalidaId = @SalidaId
                ORDER BY NumeroAsiento;
                """;

            await using var cn = await _fabrica.AbrirDelPerfilAsync(ct);
            await using var cmd = Ejecutor.Consulta(cn, sql);
            cmd.Agregar("@SalidaId", SqlDbType.Int, salidaId);

            var asientos = new List<AsientoMapa>();
            string ruta = string.Empty, estadoSalida = string.Empty;
            DateTime sale = default;

            await using var r = await cmd.ExecuteReaderAsync(ct);
            while (await r.ReadAsync(ct))
            {
                ruta = r.Texto("Ruta");
                estadoSalida = r.Texto("EstadoSalida");
                sale = r.FechaUtc("SaleUtc");
                asientos.Add(new AsientoMapa(
                    Convert.ToInt16(r["NumeroAsiento"]),
                    Convert.ToByte(r["Piso"]),
                    r.Texto("Tipo"),
                    r.Monto("Precio"),
                    r.Texto("EstadoAsiento") switch
                    {
                        "CONFIRMADO" => EstadoAsiento.Confirmado,
                        "SEPARADO" => EstadoAsiento.Separado,
                        "RETENIDO" => EstadoAsiento.Retenido,
                        _ => EstadoAsiento.Libre
                    },
                    r.FechaUtcONula("VenceUtc")));
            }

            if (asientos.Count == 0) return null;

            var resumen = new SalidaResumen(
                salidaId, ruta, sale, estadoSalida, asientos.Count,
                asientos.Count(a => a.Estado == EstadoAsiento.Libre),
                asientos.Count(a => a.Estado == EstadoAsiento.Retenido),
                asientos.Count(a => a.Estado == EstadoAsiento.Separado),
                asientos.Count(a => a.Estado == EstadoAsiento.Confirmado),
                asientos.Min(a => a.Precio));

            return new MapaSalida(resumen, asientos);
        });
}
