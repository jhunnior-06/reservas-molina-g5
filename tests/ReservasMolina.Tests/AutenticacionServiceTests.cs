using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Seguridad;
using ReservasMolina.Core.Servicios;

namespace ReservasMolina.Tests;

public class AutenticacionServiceTests
{
    private sealed class CredencialesFalsas : ICredencialesRepositorio
    {
        public Credencial? Credencial { get; set; }
        public List<bool> Accesos { get; } = [];

        public Task<Credencial?> ObtenerAsync(string usuario, CancellationToken ct) =>
            Task.FromResult(Credencial is not null && Credencial.Usuario == usuario ? Credencial : null);

        public Task RegistrarAccesoAsync(string usuario, bool exitoso, CancellationToken ct)
        {
            Accesos.Add(exitoso);
            return Task.CompletedTask;
        }
    }

    private static readonly string Hash = HashClaves.Crear("Molina#2026");

    [Fact]
    public async Task ClaveCorrecta_DevuelvePerfil()
    {
        var repo = new CredencialesFalsas { Credencial = new("cliente1", Hash, Perfil.Web, true, null) };
        var servicio = new AutenticacionService(repo, TimeProvider.System);

        var r = await servicio.ValidarAsync("cliente1", "Molina#2026");

        Assert.True(r.Exitoso);
        Assert.Equal(Perfil.Web, r.Perfil);
        Assert.Equal(new[] { true }, repo.Accesos);
    }

    [Fact]
    public async Task ClaveIncorrecta_MensajeGenericoYRegistraFallo()
    {
        var repo = new CredencialesFalsas { Credencial = new("cliente1", Hash, Perfil.Web, true, null) };
        var servicio = new AutenticacionService(repo, TimeProvider.System);

        var r = await servicio.ValidarAsync("cliente1", "otra");

        Assert.False(r.Exitoso);
        Assert.Equal(AutenticacionService.MensajeGenerico, r.Mensaje);
        Assert.Equal(new[] { false }, repo.Accesos);
    }

    [Fact]
    public async Task UsuarioInexistente_MismoMensajeGenerico()
    {
        var servicio = new AutenticacionService(new CredencialesFalsas(), TimeProvider.System);
        var r = await servicio.ValidarAsync("nadie", "Molina#2026");
        Assert.Equal(AutenticacionService.MensajeGenerico, r.Mensaje);
    }

    [Fact]
    public async Task CuentaBloqueada_NoPermiteIngresar()
    {
        var repo = new CredencialesFalsas
        {
            Credencial = new("cliente1", Hash, Perfil.Web, true, DateTime.UtcNow.AddMinutes(10))
        };
        var servicio = new AutenticacionService(repo, TimeProvider.System);

        var r = await servicio.ValidarAsync("cliente1", "Molina#2026");

        Assert.False(r.Exitoso);
        Assert.Contains("bloqueada", r.Mensaje);
    }
}
