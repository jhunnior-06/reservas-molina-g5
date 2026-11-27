using ReservasMolina.Core.Errores;

namespace ReservasMolina.Core.Comun;

/// <summary>
/// Reintenta una operación completa cuando SQL Server la elige como víctima de un
/// deadlock (error 1205). Las demás excepciones se propagan sin reintentar.
/// </summary>
public sealed class PoliticaReintento
{
    private readonly int _maxIntentos;
    private readonly TimeSpan _esperaBase;

    public PoliticaReintento(int maxIntentos = 3, TimeSpan? esperaBase = null)
    {
        if (maxIntentos < 1) throw new ArgumentOutOfRangeException(nameof(maxIntentos));
        _maxIntentos = maxIntentos;
        _esperaBase = esperaBase ?? TimeSpan.FromMilliseconds(150);
    }

    public int MaxIntentos => _maxIntentos;

    public async Task<T> EjecutarAsync<T>(Func<CancellationToken, Task<T>> operacion, CancellationToken ct = default)
    {
        for (var intento = 1; ; intento++)
        {
            try
            {
                return await operacion(ct);
            }
            catch (DeadlockException) when (intento < _maxIntentos)
            {
                // Espera creciente para que la otra transacción termine antes del siguiente intento.
                await Task.Delay(_esperaBase * intento, ct);
            }
        }
    }

    public Task EjecutarAsync(Func<CancellationToken, Task> operacion, CancellationToken ct = default) =>
        EjecutarAsync<bool>(async c =>
        {
            await operacion(c);
            return true;
        }, ct);
}
