using ReservasMolina.Core.Abstracciones;

namespace ReservasMolina.Core.Servicios;

/// <summary>
/// Expira las retenciones vencidas (venta.usp_ExpirarReserva). En la nube no hay una tarea
/// programada cada minuto, por eso la aplicación la ejecuta antes de mostrar el mapa y antes
/// de reservar. Si falla, no se interrumpe al usuario: la confirmación de todas formas
/// rechaza una retención vencida y el próximo intento la liberará.
/// </summary>
public sealed class ExpiracionService
{
    private readonly IReservasRepositorio _reservas;

    public ExpiracionService(IReservasRepositorio reservas) => _reservas = reservas;

    public async Task<int> ExpirarVencidasAsync(CancellationToken ct = default)
    {
        try
        {
            return await _reservas.ExpirarVencidasAsync(ct);
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            return 0;
        }
    }
}
