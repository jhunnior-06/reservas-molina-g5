using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Modelos;

namespace ReservasMolina.Core.Servicios;

/// <summary>Consulta de salidas y del mapa de asientos.</summary>
public sealed class SalidaService
{
    private readonly ISalidasRepositorio _salidas;
    private readonly ExpiracionService _expiracion;

    public SalidaService(ISalidasRepositorio salidas, ExpiracionService expiracion)
    {
        _salidas = salidas;
        _expiracion = expiracion;
    }

    public Task<IReadOnlyList<SalidaResumen>> ListarAsync(DateOnly? fechaLima, CancellationToken ct = default) =>
        _salidas.ListarAsync(fechaLima, ct);

    public async Task<MapaSalida?> ObtenerMapaAsync(int salidaId, CancellationToken ct = default)
    {
        // Antes de mostrar el mapa se liberan las retenciones vencidas,
        // para que el usuario no vea como ocupado un asiento que ya expiró.
        await _expiracion.ExpirarVencidasAsync(ct);
        return await _salidas.ObtenerMapaAsync(salidaId, ct);
    }
}
