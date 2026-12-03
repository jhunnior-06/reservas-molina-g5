using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Comun;
using ReservasMolina.Core.Errores;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Servicios;

namespace ReservasMolina.Tests;

public class PagosTests
{
    /// <summary>Repositorio falso: registra lo que se pidió y puede simular un deadlock.</summary>
    private sealed class ReservasFalso : IReservasRepositorio
    {
        public List<(long Id, ModalidadPago Modalidad)> Pagos { get; } = [];
        public List<long> SaldosCobrados { get; } = [];
        public int DeadlocksPendientes { get; set; }

        public Task ConfirmarAsync(long reservaId, ModalidadPago modalidad, CancellationToken ct)
        {
            if (DeadlocksPendientes-- > 0) throw new DeadlockException("1205");
            Pagos.Add((reservaId, modalidad));
            return Task.CompletedTask;
        }

        public Task<decimal> PagarSaldoAsync(long reservaId, CancellationToken ct)
        {
            SaldosCobrados.Add(reservaId);
            return Task.FromResult(112m);
        }

        public Task<ReservaCreada> CrearAsync(SolicitudReserva solicitud, CancellationToken ct) =>
            throw new NotSupportedException();
        public Task CancelarAsync(long reservaId, CancellationToken ct) => Task.CompletedTask;
        public Task<IReadOnlyList<ReservaResumen>> ListarAsync(int? salidaId, CancellationToken ct) =>
            Task.FromResult<IReadOnlyList<ReservaResumen>>([]);
        public Task<int> ExpirarVencidasAsync(CancellationToken ct) => Task.FromResult(0);
        public Task<Boleto?> ObtenerBoletoAsync(long reservaId, CancellationToken ct) => Task.FromResult<Boleto?>(null);
    }

    private static (ReservaService Servicio, ReservasFalso Repo) Crear()
    {
        var repo = new ReservasFalso();
        var servicio = new ReservaService(repo, new ExpiracionService(repo), new PoliticaReintento(3, TimeSpan.Zero));
        return (servicio, repo);
    }

    [Fact]
    public async Task Pagar_EnviaLaModalidadElegida()
    {
        var (servicio, repo) = Crear();

        await servicio.PagarAsync(7, ModalidadPago.Total);
        await servicio.PagarAsync(8, ModalidadPago.Adelanto);

        Assert.Equal(new[] { (7L, ModalidadPago.Total), (8L, ModalidadPago.Adelanto) }, repo.Pagos);
    }

    [Fact]
    public async Task Pagar_AnteUnDeadlock_SeReintenta()
    {
        var (servicio, repo) = Crear();
        repo.DeadlocksPendientes = 1;

        await servicio.PagarAsync(9, ModalidadPago.Total);

        Assert.Single(repo.Pagos);
    }

    [Fact]
    public async Task CobrarSaldo_DevuelveElMontoCobrado()
    {
        var (servicio, repo) = Crear();

        var saldo = await servicio.CobrarSaldoAsync(10);

        Assert.Equal(112m, saldo);
        Assert.Equal(new[] { 10L }, repo.SaldosCobrados);
    }

    [Theory]
    [InlineData(90, "S/ 90.00")]
    [InlineData(48.3, "S/ 48.30")]
    [InlineData(1250.5, "S/ 1,250.50")]
    public void Soles_FormatoPeruano(double monto, string esperado) =>
        Assert.Equal(esperado, Moneda.Soles((decimal)monto));
}
