# SOLÜA Studio

Portal interno de operación del estudio SOLÜA (Monterrey).
Lado interno de **My SOLÜA**: agenda, clientes, paquetes, ocupación y política de asistencia.

- `index.html` — el portal completo (una sola página).
- `solua_01_esquema.sql` — esquema, reglas y seguridad por filas.
- `solua_02_catalogos.sql` — catálogos iniciales y política de asistencia.

Los datos viven en Supabase (proyecto `solua-studio`). El acceso es por
correo y contraseña, y los permisos se aplican en el servidor:
dirección, recepción e instructora ven y pueden cosas distintas.
