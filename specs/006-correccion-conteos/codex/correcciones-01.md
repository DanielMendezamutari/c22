# Correcciones 01 · Spec 006 (revisión de QA a la entrega del encargo-01)

QA corrió todo con red (tú no pudiste):

- `php artisan test`: 234 en verde, 1 incompleta preexistente. ✅
- `flutter analyze`: 0 errores, 9 warnings, 246 infos (igual que la línea base). ✅
- `flutter test`: 2 fallas, ambas en tu `test/screens/correccion_conteo_integracion_test.dart`. ❌

## Única corrección

**Criterio 10 en cierre y corrección.** A 360 px, `lib/presentation/widgets/bottle_fraction_selector.dart:220` (el `Row` de "Salida / Venta estimada: … botellas" / "¡Conteo mayor al disponible …!") se desborda **150 px**. Esa fila solo aparece con `esCierre: true`, por eso tu prueba lo detecta y la del conteo inicial no.

- El texto debe poder ocupar el ancho disponible y partirse en dos líneas si no cabe (p. ej. `Flexible`/`Expanded` + `softWrap`), sin cortar el número.
- Revisa en el mismo widget cualquier otra fila que solo aparece en el cierre (la de Inicial / Ingresos / Disp.) con la misma vara: nada se desborda a 360 px.
- Agrega en `test/widgets/bottle_fraction_selector_test.dart` **una prueba nueva** (no modifiques las existentes) que monte el selector a 360 px con `esCierre: true`, `cantidadInicial`, `ingresos` y `totalDisponible` grandes (p. ej. 1234.75) y un valor mayor al disponible, y que exija `tester.takeException()` nulo.

## Límites

Los mismos del encargo-01. Sin commit ni push.

## Cómo comprobar

```sh
cd frontend/puntofrio_app && flutter analyze --no-pub && flutter test --no-pub test/widgets test/screens
```
(Si tu entorno no deja correr `flutter test`, dilo; QA lo corre.)
