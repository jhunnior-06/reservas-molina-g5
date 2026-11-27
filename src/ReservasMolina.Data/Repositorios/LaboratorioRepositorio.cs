using System.Data;
using Microsoft.Data.SqlClient;
using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Data.Infraestructura;

namespace ReservasMolina.Data.Repositorios;

/// <summary>
/// Ejecuta los procedimientos del esquema lab. Cada llamada abre SU PROPIA conexión, de modo
/// que dos llamadas simultáneas son dos sesiones distintas de SQL Server (dos SPID).
/// </summary>
public sealed class LaboratorioRepositorio : ILaboratorioRepositorio
{
    private readonly FabricaConexiones _fabrica;

    public LaboratorioRepositorio(FabricaConexiones fabrica) => _fabrica = fabrica;

    public Task ReiniciarAsync(CancellationToken ct) =>
        Protegido.EjecutarAsync(async () =>
        {
            await using var cn = await _fabrica.AbrirAsync(TipoConexion.Laboratorio, ct);
            await using var cmd = Ejecutor.Procedimiento(cn, "lab.usp_Reiniciar");
            await cmd.ExecuteNonQueryAsync(ct);
        });

    public Task<ResultadoSesionLab> ReservarConEsperaAsync(string sesion, short asiento, int esperaMs, bool confirmar, CancellationToken ct) =>
        EjecutarAsync(sesion, $"Reservar asiento {asiento}" + (esperaMs > 0 ? $" y esperar {esperaMs} ms" : string.Empty),
            "lab.usp_ReservarConEspera", cmd =>
            {
                cmd.Agregar("@Asiento", SqlDbType.SmallInt, asiento);
                cmd.Agregar("@EsperaMs", SqlDbType.Int, esperaMs);
                cmd.Agregar("@Confirmar", SqlDbType.Bit, confirmar);
            }, ct);

    public Task<ResultadoSesionLab> LeerAsientoAsync(string sesion, short asiento, string nivelAislamiento, CancellationToken ct) =>
        EjecutarAsync(sesion, $"Leer asiento {asiento} con {nivelAislamiento}", "lab.usp_LeerAsiento", cmd =>
        {
            cmd.Agregar("@Asiento", SqlDbType.SmallInt, asiento);
            cmd.Agregar("@Nivel", SqlDbType.VarChar, nivelAislamiento, 20);
        }, ct);

    public Task<ResultadoSesionLab> BloquearEnOrdenAsync(string sesion, short primero, short segundo, int esperaMs, bool prioridadBaja, CancellationToken ct) =>
        EjecutarAsync(sesion, $"Bloquear {primero} → {segundo}" + (prioridadBaja ? " (DEADLOCK_PRIORITY LOW)" : string.Empty),
            "lab.usp_BloquearEnOrden", cmd =>
            {
                cmd.Agregar("@Primero", SqlDbType.SmallInt, primero);
                cmd.Agregar("@Segundo", SqlDbType.SmallInt, segundo);
                cmd.Agregar("@EsperaMs", SqlDbType.Int, esperaMs);
                cmd.Agregar("@PrioridadBaja", SqlDbType.Bit, prioridadBaja);
            }, ct);

    private Task<ResultadoSesionLab> EjecutarAsync(string sesion, string detalle, string procedimiento,
                                                   Action<SqlCommand> parametros, CancellationToken ct) =>
        Protegido.EjecutarAsync(async () =>
        {
            await using var cn = await _fabrica.AbrirAsync(TipoConexion.Laboratorio, ct);
            await using var cmd = Ejecutor.Procedimiento(cn, procedimiento);
            cmd.CommandTimeout = 60;
            parametros(cmd);

            await using var r = await cmd.ExecuteReaderAsync(ct);
            if (!await r.ReadAsync(ct))
                throw new InvalidOperationException($"{procedimiento} no devolvió resultados.");

            return new ResultadoSesionLab(
                sesion,
                r.Entero("Spid"),
                detalle,
                r.Texto("Resultado"),
                r.TieneColumna("ReservaId") ? r.LargoONulo("ReservaId") : null,
                r.EnteroONulo("Error"),
                r.TextoONulo("Mensaje"),
                r.FechaUtc("InicioUtc"),
                r.FechaUtc("FinUtc"));
        });
}
