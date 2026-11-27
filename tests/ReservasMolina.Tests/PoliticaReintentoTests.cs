using ReservasMolina.Core.Comun;
using ReservasMolina.Core.Errores;

namespace ReservasMolina.Tests;

public class PoliticaReintentoTests
{
    private static readonly PoliticaReintento Politica = new(maxIntentos: 3, esperaBase: TimeSpan.Zero);

    [Fact]
    public async Task Deadlock_SeReintentaHastaTenerExito()
    {
        var intentos = 0;
        var resultado = await Politica.EjecutarAsync(_ =>
        {
            intentos++;
            if (intentos < 3) throw new DeadlockException("1205");
            return Task.FromResult("ok");
        });

        Assert.Equal("ok", resultado);
        Assert.Equal(3, intentos);
    }

    [Fact]
    public async Task Deadlock_SeAgotanLosIntentos_PropagaLaExcepcion()
    {
        var intentos = 0;
        await Assert.ThrowsAsync<DeadlockException>(() => Politica.EjecutarAsync<int>(_ =>
        {
            intentos++;
            throw new DeadlockException("1205");
        }));
        Assert.Equal(3, intentos);
    }

    [Fact]
    public async Task ConflictoDeAsiento_NoSeReintenta()
    {
        var intentos = 0;
        await Assert.ThrowsAsync<AsientoNoDisponibleException>(() => Politica.EjecutarAsync<int>(_ =>
        {
            intentos++;
            throw new AsientoNoDisponibleException("ocupado");
        }));
        Assert.Equal(1, intentos);
    }
}
