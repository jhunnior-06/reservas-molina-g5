using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using ReservasMolina.Core.Comun;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Servicios;
using ReservasMolina.Web.Infraestructura;

namespace ReservasMolina.Web.Pages.Pasajeros;

public class EditarModel : PaginaBase
{
    private readonly PasajeroService _pasajeros;
    private readonly SalidaService _salidas;
    private readonly ReservaService _reservas;

    public EditarModel(PasajeroService pasajeros, SalidaService salidas, ReservaService reservas)
    {
        _pasajeros = pasajeros;
        _salidas = salidas;
        _reservas = reservas;
    }

    [BindProperty]
    public FormularioPasajero Formulario { get; set; } = new();

    /// <summary>Salida y asiento opcionales: al registrar a un pasajero nuevo se le puede retener un asiento.</summary>
    [BindProperty]
    public int? SalidaId { get; set; }

    [BindProperty]
    public short? Asiento { get; set; }

    /// <summary>Salidas abiertas que todavía no parten y tienen asientos libres.</summary>
    public IReadOnlyList<SalidaResumen> Salidas { get; private set; } = [];

    public string? MensajeError { get; private set; }

    public bool EsNuevo => RouteData.Values["id"] is null;

    public async Task<IActionResult> OnGetAsync(int? id, CancellationToken ct)
    {
        if (id is null)
        {
            await CargarSalidasAsync(ct);
            return Page();
        }

        var p = await _pasajeros.ObtenerAsync(id.Value, ct);
        if (p is null) return NotFound();

        Formulario = new FormularioPasajero
        {
            Codigo = p.Codigo,
            Apellidos = p.Apellidos ?? string.Empty,
            Nombres = p.Nombres,
            TipoDocumento = p.TipoDocumento ?? TiposDocumento.Dni,
            NumeroDocumento = p.NumeroDocumento ?? string.Empty,
            Telefono = p.Telefono,
            Edad = p.Edad
        };
        return Page();
    }

    /// <summary>Mapa de asientos de una salida (libres y ocupados), para mostrarlo al cliente en el mostrador.</summary>
    public async Task<IActionResult> OnGetAsientosAsync(int salidaId, CancellationToken ct)
    {
        var mapa = await _salidas.ObtenerMapaAsync(salidaId, ct);
        if (mapa is null) return NotFound();
        return new JsonResult(mapa.Asientos
            .OrderBy(a => a.Numero)
            .Select(a => new
            {
                numero = a.Numero,
                piso = a.Piso,
                tipo = a.Tipo,
                precio = a.Precio,
                estado = a.Estado.ToString().ToLowerInvariant()
            }));
    }

    public async Task<IActionResult> OnPostAsync(int? id, CancellationToken ct)
    {
        if (!ModelState.IsValid)
        {
            if (id is null) await CargarSalidasAsync(ct);
            return Page();
        }

        int? nuevoId = null;
        var resultado = await IntentarAsync(async () =>
        {
            var datos = Formulario.ADatos();
            if (id is null)
                nuevoId = await _pasajeros.CrearAsync(datos, ct);
            else
                await _pasajeros.EditarAsync(id.Value, datos, ct);
            Exito("Pasajero guardado.");
        });
        if (resultado is not null) return resultado;

        if (TempData.Peek(ClaveError) is string error)
        {
            MensajeError = error;
            TempData.Remove(ClaveError);
            if (id is null) await CargarSalidasAsync(ct);
            return Page();
        }

        // Pasajero nuevo con asiento elegido: se retiene el asiento y se cobra en Reservas.
        if (nuevoId is not null && SalidaId is not null && Asiento is not null)
        {
            ReservaCreada? creada = null;
            var pasajero = nuevoId.Value;
            var reserva = await IntentarAsync(async () => creada = await _reservas.CrearAsync(
                new SolicitudReserva(SalidaId.Value, pasajero, [new AsientoSolicitado(Asiento.Value, pasajero)]), ct));
            if (reserva is not null) return reserva;

            if (creada is not null)
            {
                Exito($"Pasajero guardado y asiento {Asiento} retenido (reserva {creada.ReservaId}). " +
                      $"Cobre el total o el adelanto antes de las {HoraLima.DesdeUtc(creada.VenceUtc):HH:mm} (hora de Lima).");
                return RedirectToPage("/Reservas/Index");
            }

            // El pasajero ya quedó guardado, pero el asiento se ocupó: se elige otro en el mapa.
            return RedirectToPage("/Salidas/Mapa", new { id = SalidaId.Value });
        }

        return RedirectToPage("./Index");
    }

    private async Task CargarSalidasAsync(CancellationToken ct)
    {
        var ahora = DateTime.UtcNow;
        Salidas = (await _salidas.ListarAsync(null, ct))
            .Where(s => s.SaleUtc > ahora && s.Libres > 0 && s.EstadoSalida == "ABIERTA")
            .OrderBy(s => s.SaleUtc)
            .ToList();
    }

    public sealed class FormularioPasajero
    {
        [StringLength(20)]
        public string? Codigo { get; set; }

        [Required(ErrorMessage = "Ingrese los apellidos.")]
        [StringLength(100)]
        public string Apellidos { get; set; } = string.Empty;

        [Required(ErrorMessage = "Ingrese los nombres.")]
        [StringLength(100)]
        public string Nombres { get; set; } = string.Empty;

        [Required(ErrorMessage = "Elija el tipo de documento.")]
        public string TipoDocumento { get; set; } = TiposDocumento.Dni;

        [Required(ErrorMessage = "Ingrese el número de documento.")]
        [StringLength(15)]
        public string NumeroDocumento { get; set; } = string.Empty;

        [StringLength(20)]
        public string? Telefono { get; set; }

        [Required(ErrorMessage = "Ingrese la edad.")]
        [Range(0, 120, ErrorMessage = "La edad debe estar entre 0 y 120 años.")]
        public int? Edad { get; set; }

        public DatosPasajero ADatos() =>
            new(Codigo, Apellidos, Nombres, TipoDocumento, NumeroDocumento, Telefono, Edad ?? -1);
    }
}
