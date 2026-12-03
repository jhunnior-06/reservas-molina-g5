using ReservasMolina.Core.Modelos;

namespace ReservasMolina.Core.Abstracciones;

// Contratos que implementa la capa de datos. La capa de negocio no conoce SQL Server.

public interface ISalidasRepositorio
{
    Task<IReadOnlyList<SalidaResumen>> ListarAsync(DateOnly? fechaLima, CancellationToken ct);

    Task<MapaSalida?> ObtenerMapaAsync(int salidaId, CancellationToken ct);
}

public interface IReservasRepositorio
{
    Task<ReservaCreada> CrearAsync(SolicitudReserva solicitud, CancellationToken ct);

    /// <summary>Paga una retención vigente: total (confirma) o adelanto (separa).</summary>
    Task ConfirmarAsync(long reservaId, ModalidadPago modalidad, CancellationToken ct);

    /// <summary>Cobra en boletería el saldo de una reserva separada. Devuelve el monto cobrado.</summary>
    Task<decimal> PagarSaldoAsync(long reservaId, CancellationToken ct);

    Task CancelarAsync(long reservaId, CancellationToken ct);

    Task<IReadOnlyList<ReservaResumen>> ListarAsync(int? salidaId, CancellationToken ct);

    Task<int> ExpirarVencidasAsync(CancellationToken ct);

    /// <summary>Boleto de una reserva. Devuelve null si la reserva no existe o no le pertenece.</summary>
    Task<Boleto?> ObtenerBoletoAsync(long reservaId, CancellationToken ct);
}

public interface IPasajerosRepositorio
{
    Task<IReadOnlyList<PasajeroOpcion>> ListarOpcionesAsync(CancellationToken ct);

    /// <summary>Si <paramref name="buscar"/> tiene valor, filtra por código o por número de documento.</summary>
    Task<IReadOnlyList<Pasajero>> ListarAsync(string? buscar, CancellationToken ct);

    Task<Pasajero?> ObtenerAsync(int pasajeroId, CancellationToken ct);

    Task<int> CrearAsync(DatosPasajero datos, CancellationToken ct);

    Task EditarAsync(int pasajeroId, DatosPasajero datos, CancellationToken ct);

    Task DesactivarAsync(int pasajeroId, CancellationToken ct);

    /// <summary>Asientos vigentes de los pasajeros en salidas que todavía no parten.</summary>
    Task<IReadOnlyList<AsientoPasajero>> ListarAsientosAsync(CancellationToken ct);
}

public interface ISupervisionRepositorio
{
    Task<IReadOnlyList<OcupacionSalida>> ListarOcupacionAsync(CancellationToken ct);

    Task<IReadOnlyList<EventoAuditoria>> ListarAuditoriaAsync(FiltroAuditoria filtro, CancellationToken ct);
}

public interface ICredencialesRepositorio
{
    Task<Credencial?> ObtenerAsync(string usuario, CancellationToken ct);

    Task RegistrarAccesoAsync(string usuario, bool exitoso, CancellationToken ct);

    /// <summary>Crea una cuenta con perfil Web. La clave llega como hash.</summary>
    Task RegistrarClienteAsync(string usuario, string apellidos, string nombres, string correo, string claveHash, CancellationToken ct);
}

/// <summary>Datos de la cuenta del cliente que tiene la sesión abierta (nunca de otro).</summary>
public interface IClienteRepositorio
{
    Task<DatosCliente?> ObtenerMisDatosAsync(CancellationToken ct);

    Task ActualizarMisDatosAsync(DatosCliente datos, CancellationToken ct);
}

public interface ILaboratorioRepositorio
{
    Task ReiniciarAsync(CancellationToken ct);

    Task<ResultadoSesionLab> ReservarConEsperaAsync(string sesion, short asiento, int esperaMs, bool confirmar, CancellationToken ct);

    Task<ResultadoSesionLab> LeerAsientoAsync(string sesion, short asiento, string nivelAislamiento, CancellationToken ct);

    Task<ResultadoSesionLab> BloquearEnOrdenAsync(string sesion, short primero, short segundo, int esperaMs, bool prioridadBaja, CancellationToken ct);
}
