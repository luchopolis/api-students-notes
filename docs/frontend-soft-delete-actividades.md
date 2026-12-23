# Frontend: borrado de actividades y sub-actividades

Contexto para `student-manager-frontend` sobre un cambio en la API: eliminar una actividad o sub-actividad ya no da el error de *foreign key*. Ahora es **soft delete**: se marca como eliminada y las notas se conservan en la base de datos.

## Qué no cambia

- Endpoints: `DELETE /activities/:id` y `DELETE /sub-activities/:id`, con `Authorization: Bearer <token>`.
- La respuesta de éxito es `200` sin cuerpo. No intentar parsear JSON.
- Las respuestas de actividades y sub-actividades tienen la misma forma; no exponen `deletedAt`.

## Qué cambia

| Situación | Comportamiento |
| --- | --- |
| Eliminar una actividad con notas o sub-actividades | Funciona. Sus sub-actividades se eliminan con ella. |
| Listar actividades o sub-actividades | No devuelve las eliminadas. |
| `GET`, `PATCH` o `DELETE` sobre una eliminada | `404` |
| Crear una nota o sub-actividad sobre una eliminada | `404` |
| Listar las notas de una inscripción | No incluye las de actividades o sub-actividades eliminadas. |
| `GET`, `PATCH` o `DELETE` sobre una de esas notas | `404` |
| Crear otra con el mismo nombre que una eliminada | Permitido. Es nueva y **no** recupera las notas anteriores. |

No hay endpoint para restaurar: desde la app, el borrado es definitivo.

## Qué hacer en el frontend

### 1. Pedir confirmación antes de borrar
Texto sugerido: «¿Eliminar "Quiz"? Sus notas dejarán de contar y no se podrá deshacer desde la aplicación.» En actividades con sub-actividades, indicar que también se eliminan.

### 2. Refrescar después de borrar
Volver a pedir la lista de actividades (o sub-actividades) y las notas calculadas que estén en pantalla.

### 3. Avisar si los pesos no suman 100
Al borrar, los pesos restantes dejan de sumar 100. Hasta que se reajusten:

- Los endpoints de cálculo (`/enrollments/:enrollmentId/grades/...`) responden `400`, por ejemplo `Activities of evaluation <id> weights must add up to 100 (currently 70).`
- La vista previa y la generación del Excel (`/period-files`) no fallan: dejan vacía esa evaluación y reportan a **todos** los estudiantes en `incompleteStudents`, aunque tengan sus notas puestas.

Mostrar la suma actual de pesos en la pantalla de actividades y un aviso cuando no sea 100. Recordar que las actividades son por materia (`subjectId`), así que la suma se calcula por evaluación y materia.

### 4. Casos límite
- Si se borran **todas** las sub-actividades, la actividad vuelve a calificarse directamente. Si nunca tuvo nota propia, aparecerá como sin calificar.
- Si una evaluación se queda sin actividades, su cálculo responde `400`.
- Ante un `404` al borrar (ya eliminada, por ejemplo en otra pestaña), refrescar la lista en vez de mostrar un error.
