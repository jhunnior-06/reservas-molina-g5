"""Genera azure/instalar_azure.sql a partir de los scripts 01, 02, 03, 04 y 09.

Uso (desde la carpeta database):  python azure/generar_instalar_azure.py
Quita lo que Azure SQL Database no admite: CREATE/DROP DATABASE, USE y el modelo de recuperación.
"""
import pathlib
import re

BASE = pathlib.Path(__file__).resolve().parent.parent
SCRIPTS = ["02_programacion_servidor.sql", "03_seguridad.sql", "04_datos_demo.sql", "09_usuarios_aplicacion.sql"]

ENCABEZADO = """/* =====================================================================
   IS-382 – Proyecto final, Grupo 5
   INSTALACIÓN EN AZURE SQL DATABASE (un solo script, generado)

   Generado con azure/generar_instalar_azure.py a partir de los scripts
   01, 02, 03, 04 y 09, sin la creación de la base, sin USE y sin el
   modelo de recuperación (Azure SQL no los admite).

   Pasos:
   1. Cree en Azure la base SistemaReservasMolina (Azure SQL Database).
   2. Conéctese a ESA base con SSMS o Azure Data Studio (no a master).
   3. Cambie las contraseñas de la sección 09 (al final del script).
   4. Ejecute el script completo (F5).

   Nota: Azure SQL tiene READ_COMMITTED_SNAPSHOT activado por defecto.
   Por eso las lecturas de demostración usan READCOMMITTEDLOCK, y la regla
   del asiento único se garantiza con UPDLOCK y el índice único filtrado,
   que funcionan igual con o sin RCSI.
   ===================================================================== */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- Si la base ya está instalada, no se vuelve a ejecutar nada (evita errores y datos repetidos).
IF OBJECT_ID(N'cat.Parametro') IS NOT NULL
BEGIN
    PRINT N'La base ya está instalada. Para actualizarla use los scripts de actualización (por ejemplo, 10_registro_clientes.sql).';
    SET NOEXEC ON;
END;
GO
"""


def seccion(nombre: str, texto: str) -> str:
    texto = re.sub(r"(?m)^USE [^\n]*\n", "", texto)
    return (f"\n/* #####################################################################\n"
            f"   {nombre}\n"
            f"   ##################################################################### */\n{texto}")


def main() -> None:
    s01 = (BASE / "01_crear_base.sql").read_text(encoding="utf-8")
    partes = [ENCABEZADO, seccion("01_crear_base.sql (desde la creación de esquemas)",
                                  s01[s01.index("SET ANSI_NULLS ON;"):])]
    partes += [seccion(n, (BASE / n).read_text(encoding="utf-8")) for n in SCRIPTS]
    partes.append("\nSET NOEXEC OFF;\nGO\n")
    destino = BASE / "azure" / "instalar_azure.sql"
    destino.write_text("".join(partes), encoding="utf-8")
    print(f"Generado {destino}")


if __name__ == "__main__":
    main()
