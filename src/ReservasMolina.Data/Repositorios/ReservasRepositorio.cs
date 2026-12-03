using System.Data;
using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Errores;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Data.Infraestructura;

namespace ReservasMolina.Data.Repositorios;

/// <summary>Operaciones de reserva: todas pasan por procedimientos almacenados del esquema venta.</summary>
public sealed class ReservasRepositorio : IReservasRepositorio
{
    private readonly FabricaConexiones _fabrica;

    public ReservasRepositorio(FabricaConexiones fabrica) => _fabrica = fabrica;

    public Task<ReservaCreada> CrearAsync(SolicitudReserva solicitud, CancellationToken ct) =>
        Protegido.EjecutarAsync(async () =>
        {
            var primero = solicitud.Asientos[0];
            var segundo = solicitud.Asientos.Count > 1 ? solicitud.Asientos[1] : null;

            await using var cn = await _fabrica.AbrirDelPerfilAsync(ct);
            await using var cmd = Ejecutor.Procedimiento(cn, "venta.usp_CrearReserva");
            cmd.Agregar("@SalidaId", SqlDbType.Int, solicitud.SalidaId);
            cmd.Agregar("@SolicitanteId", SqlDbType.Int, solicitud.SolicitanteId);
            cmd.Agregar("@Asiento1", SqlDbType.SmallInt, primero.Numero);
            cmd.Agregar("@Pasajero1", SqlDbType.Int, primero.PasajeroId);
            cmd.Agregar("@Asiento2", SqlDbType.SmallInt, segundo?.Numero);
            cmd.Agregar("@Pasajero2", SqlDbType.Int, segundo?.PasajeroId);
            var reservaId = cmd.Salida("@ReservaId", SqlDbType.BigInt);
            var vence = cmd.Salida("@VenceUtc", SqlDbType.DateTime2);

            await cmd.ExecuteNonQueryAsync(ct);

            return new ReservaCreada(
                Convert.ToInt64(reservaId.Value),
                DateTime.SpecifyKind(Convert.ToDateTime(vence.Value), DateTimeKind.Utc));
        });

    public Task ConfirmarAsync(long reservaId, ModalidadPago modalidad, CancellationToken ct) =>
        Protegido.EjecutarAsync(async () =>
        {
            await using var cn = await _fabrica.AbrirDelPerfilAsync(ct);
            await using var cmd = Ejecutor.Procedimiento(cn, "venta.usp_ConfirmarReserva");
            cmd.Agregar("@ReservaId", SqlDbType.BigInt, reservaId);
            cmd.Agregar("@Modalidad", SqlDbType.VarChar, modalidad == ModalidadPago.Adelanto ? "ADELANTO" : "TOTAL", 10);
            await cmd.ExecuteNonQueryAsync(ct);
        });

    public Task<decimal> PagarSaldoAsync(long reservaId, CancellationToken ct) =>
        Protegido.EjecutarAsync(async () =>
        {
            await using var cn = await _fabrica.AbrirDelPerfilAsync(ct);
            await using var cmd = Ejecutor.Procedimiento(cn, "venta.usp_PagarSaldo");
            cmd.Agregar("@ReservaId", SqlDbType.BigInt, reservaId);
            var saldo = cmd.Salida("@Saldo", SqlDbType.Decimal);
            saldo.Precision = 9;
            saldo.Scale = 2;
            await cmd.ExecuteNonQueryAsync(ct);
            return saldo.Value is DBNull or null ? 0m : Convert.ToDecimal(saldo.Value);
        });

    public Task CancelarAsync(long reservaId, CancellationToken ct) =>
        EjecutarConReservaAsync("venta.usp_CancelarReserva", reservaId, ct);

    public Task<IReadOnlyList<ReservaResumen>> ListarAsync(int? salidaId, CancellationToken ct) =>
        Protegido.EjecutarAsync<IReadOnlyList<ReservaResumen>>(async () =>
        {
            await using var cn = await _fabrica.AbrirDelPerfilAsync(ct);
            await using var cmd = Ejecutor.Procedimiento(cn, "venta.usp_ListarReservas");
            cmd.Agregar("@SalidaId", SqlDbType.Int, salidaId);

            var lista = new List<ReservaResumen>();
            await using var r = await cmd.ExecuteReaderAsync(ct);
            while (await r.ReadAsync(ct))
            {
                lista.Add(new ReservaResumen(
                    Convert.ToInt64(r["ReservaId"]), r.Entero("SalidaId"), r.Texto("Ruta"), r.FechaUtc("SaleUtc"),
                    r.Texto("Canal"), r.Texto("Estado"), r.Texto("CreadaPor"), r.FechaUtc("CreadaUtc"),
                    r.FechaUtc("VenceUtc"), r.FechaUtcONula("ConfirmadaUtc"), r.Entero("SegundosRestantes"),
                    r.Texto("Asientos"), r.Monto("MontoTotal"), r.Monto("MontoPagado"), r.Monto("Saldo"),
                    r.Monto("MontoAdelanto"), Convert.ToBoolean(r["AdmiteAdelanto"])));
            }
            return lista;
        });

    public async Task<Boleto?> ObtenerBoletoAsync(long reservaId, CancellationToken ct)
    {
        try
        {
            return await Protegido.EjecutarAsync<Boleto?>(async () =>
            {
                await using var cn = await _fabrica.AbrirDelPerfilAsync(ct);
                await using var cmd = Ejecutor.Procedimiento(cn, "venta.usp_ObtenerBoleto");
                cmd.Agregar("@ReservaId", SqlDbType.BigInt, reservaId);

                await using var r = await cmd.ExecuteReaderAsync(ct);
                if (!await r.ReadAsync(ct))
                    return null;

                var id = Convert.ToInt64(r["ReservaId"]);
                var origen = r.Texto("Origen");
                var destino = r.Texto("Destino");
                var sale = r.FechaUtc("SaleUtc");
                var bus = r.Texto("Bus");
                var servicio = r.Texto("Servicio");
                var canal = r.Texto("Canal");
                var estado = r.Texto("Estado");
                var creadaPor = r.Texto("CreadaPor");
                var creada = r.FechaUtc("CreadaUtc");
                var vence = r.FechaUtc("VenceUtc");
                var confirmada = r.FechaUtcONula("ConfirmadaUtc");
                var total = r.Monto("MontoTotal");
                var pagado = r.Monto("MontoPagado");
                var saldo = r.Monto("Saldo");

                var asientos = new List<AsientoBoleto>();
                if (await r.NextResultAsync(ct))
                {
                    while (await r.ReadAsync(ct))
                    {
                        asientos.Add(new AsientoBoleto(
                            Convert.ToInt16(r["NumeroAsiento"]), Convert.ToInt32(r["Piso"]), r.Texto("Tipo"),
                            r.Texto("CodigoPasajero"), r.TextoONulo("NombrePasajero"), r.TextoONulo("DocumentoPasajero"),
                            r.Monto("Precio")));
                    }
                }

                return new Boleto(id, origen, destino, sale, bus, servicio, canal, estado, creadaPor, creada,
                                  vence, confirmada, total, pagado, saldo, asientos);
            });
        }
        catch (ReglaNegocioException ex) when (ex.Codigo == 50070)
        {
            // La reserva no existe o es de otro cliente: se trata igual que "no encontrada".
            return null;
        }
    }

    public Task<int> ExpirarVencidasAsync(CancellationToken ct) =>
        Protegido.EjecutarAsync(async () =>
        {
            // Conexión técnica con permiso solo sobre usp_ExpirarReserva.
            await using var cn = await _fabrica.AbrirAsync(TipoConexion.Tareas, ct);
            await using var cmd = Ejecutor.Procedimiento(cn, "venta.usp_ExpirarReserva");
            var expiradas = cmd.Salida("@Expiradas", SqlDbType.Int);
            await cmd.ExecuteNonQueryAsync(ct);
            return expiradas.Value is int n ? n : 0;
        });

    private Task EjecutarConReservaAsync(string procedimiento, long reservaId, CancellationToken ct) =>
        Protegido.EjecutarAsync(async () =>
        {
            await using var cn = await _fabrica.AbrirDelPerfilAsync(ct);
            await using var cmd = Ejecutor.Procedimiento(cn, procedimiento);
            cmd.Agregar("@ReservaId", SqlDbType.BigInt, reservaId);
            await cmd.ExecuteNonQueryAsync(ct);
        });
}
