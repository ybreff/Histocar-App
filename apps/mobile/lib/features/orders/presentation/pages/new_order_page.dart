import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/i18n/formatters.dart';
import '../../../auth/presentation/widgets/can.dart';
import '../../../../core/ui/contact_actions.dart';
import '../../../../domain/plate.dart';
import '../../../customers/domain/entities/customer_entities.dart';
import '../../../vehicles/domain/entities/vehicle_entities.dart';
import '../../domain/logic/new_order_form.dart';
import '../../domain/usecases/new_order_submitter.dart';
import '../providers/orders_list_controller.dart';
import '../../../../domain/cursor_page.dart';
import '../../domain/entities/order_entities.dart' as data;
import '../../../../core/ui/notice_banner.dart';
import '../widgets/customer_picker_sheet.dart';
import '../../../auth/domain/entities/permissions.dart';
import '../../../workshop/domain/entities/member.dart';

enum _Lookup { idle, searching, found, notFound, error }

/// Matrícula en mayúsculas y sin espacios, guiones ni puntos mientras se escribe.
class _PlateFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue old,
    TextEditingValue value,
  ) {
    final text = normalizePlate(value.text);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// "Nueva orden": matrícula → búsqueda del vehículo → (alta rápida de vehículo y cliente) → la
/// visita → crear. Solo con `work_orders.create`.
class NewOrderPage extends ConsumerStatefulWidget {
  const NewOrderPage({this.initialPlate, super.key});

  /// Matrícula precargada (p. ej. desde la ficha de un vehículo).
  final String? initialPlate;

  @override
  ConsumerState<NewOrderPage> createState() => _NewOrderPageState();
}

class _NewOrderPageState extends ConsumerState<NewOrderPage> {
  late final NewOrderSubmitter _submitter;

  final _plate = TextEditingController();
  final _brand = TextEditingController();
  final _model = TextEditingController();
  final _year = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _complaint = TextEditingController();
  final _mileage = TextEditingController();

  Timer? _debounce;
  int _generation = 0;
  _Lookup _lookup = _Lookup.idle;
  Vehicle? _found;
  String? _ownerPhone;
  int? _lastMileage;
  data.OrderSummary? _openOrder;

  CustomerMode _mode = CustomerMode.existing;
  PickedCustomer? _picked;
  String? _promisedAt;
  String? _assigneeId;
  List<Member> _members = const [];

  Map<String, String> _errors = {};
  String? _formError;
  bool _submitting = false;
  SubmitSuccess? _created;

  @override
  void initState() {
    super.initState();
    _submitter = NewOrderSubmitter(
      customers: ref.read(customersRepositoryProvider),
      vehicles: ref.read(vehiclesRepositoryProvider),
      orders: ref.read(ordersRepositoryProvider),
    );
    if (widget.initialPlate != null) {
      _plate.text = normalizePlate(widget.initialPlate!);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _scheduleLookup(immediate: true),
      );
    }
    _loadMembers();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final c in [
      _plate,
      _brand,
      _model,
      _year,
      _name,
      _phone,
      _complaint,
      _mileage,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _canAssign =>
      ref.read(canProvider(Perm.workOrdersAssign)) &&
      ref.read(canProvider(Perm.membersRead));

  Future<void> _loadMembers() async {
    if (!_canAssign) return;
    try {
      final members = await ref.read(membersRepositoryProvider).activeMembers();
      if (mounted) setState(() => _members = members);
    } catch (_) {
      // Sin lista no hay selector: la orden se crea igual y se asigna desde el detalle.
    }
  }

  NewOrderValues get _values => NewOrderValues(
    plate: _plate.text,
    brand: _brand.text,
    model: _model.text,
    year: _year.text,
    customerFullName: _name.text,
    customerPhone: _phone.text,
    complaint: _complaint.text,
    mileage: _mileage.text,
    promisedAt: _promisedAt,
    assigneeId: _assigneeId,
  );

  // --- búsqueda del vehículo ---

  void _onPlateChanged() {
    setState(() => _errors = {..._errors}..remove('plate'));
    _scheduleLookup();
  }

  void _scheduleLookup({bool immediate = false}) {
    _debounce?.cancel();
    final plate = normalizePlate(_plate.text);
    if (!isValidPlate(plate)) {
      _generation++;
      setState(() {
        _lookup = _Lookup.idle;
        _found = null;
        _openOrder = null;
      });
      return;
    }
    if (_found?.plate == plate && _lookup == _Lookup.found) return;
    if (immediate) {
      _lookupPlate(plate);
    } else {
      _debounce = Timer(
        const Duration(milliseconds: 250),
        () => _lookupPlate(plate),
      );
    }
  }

  Future<void> _lookupPlate(String plate) async {
    final generation = ++_generation;
    setState(() {
      _lookup = _Lookup.searching;
      _found = null;
      _openOrder = null;
      _ownerPhone = null;
      _lastMileage = null;
    });
    try {
      final vehicle = await ref
          .read(vehiclesRepositoryProvider)
          .findByPlate(plate);
      if (!mounted || generation != _generation) return;
      setState(() {
        _found = vehicle;
        _lookup = vehicle == null ? _Lookup.notFound : _Lookup.found;
      });
      if (vehicle != null) _loadExtras(vehicle, generation);
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() => _lookup = _Lookup.error);
    }
  }

  /// Datos de apoyo del vehículo encontrado. Si fallan, la pantalla funciona igual.
  Future<void> _loadExtras(Vehicle v, int generation) async {
    Future<T?> safe<T>(Future<T> Function() f) async {
      try {
        return await f();
      } catch (_) {
        return null;
      }
    }

    final results = await Future.wait([
      safe(() => ref.read(customersRepositoryProvider).get(v.customerId)),
      safe(() => ref.read(vehiclesRepositoryProvider).lastMileage(v.id)),
      safe(
        () =>
            ref.read(ordersRepositoryProvider).list(vehicleId: v.id, limit: 10),
      ),
    ]);
    if (!mounted || generation != _generation) return;
    final customer = results[0] as Customer?;
    final page = results[2] as CursorPage<data.OrderSummary>?;
    setState(() {
      _ownerPhone = customer?.phone;
      _lastMileage = results[1] as int?;
      _openOrder = page?.items.where((o) => !o.status.isTerminal).firstOrNull;
    });
  }

  // --- envío ---

  Future<void> _submit() async {
    if (_submitting) return;
    final values = _values;
    final errors = validateNewOrder(
      values,
      hasVehicle: _found != null,
      mode: _mode,
      picked: _picked,
    );
    setState(() {
      _errors = errors;
      _formError = null;
    });
    if (errors.isNotEmpty) return;

    setState(() => _submitting = true);
    final result = await _submitter.submit(
      values,
      vehicle: _found,
      mode: _mode,
      picked: _picked,
      canAssign: _canAssign,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    switch (result) {
      case null:
        break;
      case SubmitSuccess():
        ref.read(ordersListControllerProvider.notifier).refresh();
        setState(() => _created = result);
      case SubmitFailure():
        // Lo ya creado pasa a ser "existente" para no duplicarlo en el reintento.
        final savedVehicle = _submitter.savedVehicle;
        final savedCustomer = _submitter.savedCustomer;
        setState(() {
          _errors = result.fieldErrors;
          _formError = result.fieldErrors.isEmpty ? result.message : null;
          if (savedCustomer != null) {
            _mode = CustomerMode.existing;
            _picked = PickedCustomer(
              id: savedCustomer.id,
              fullName: savedCustomer.fullName,
              phone: savedCustomer.phone,
            );
          }
          if (savedVehicle != null && !result.plateDuplicate) {
            _found = savedVehicle;
            _lookup = _Lookup.found;
          }
        });
    }
  }

  void _another() {
    _submitter.reset();
    for (final c in [
      _plate,
      _brand,
      _model,
      _year,
      _name,
      _phone,
      _complaint,
      _mileage,
    ]) {
      c.clear();
    }
    setState(() {
      _created = null;
      _lookup = _Lookup.idle;
      _found = null;
      _picked = null;
      _promisedAt = null;
      _assigneeId = null;
      _errors = {};
      _formError = null;
      _openOrder = null;
      _mode = CustomerMode.existing;
    });
  }

  Future<void> _pickPromisedAt() async {
    final initial = _promisedAt == null
        ? toWorkshopTime(DateTime.now().toUtc())
        : workshopWallTime(_promisedAt!);
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
      helpText: 'Entrega prometida',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial.hour, minute: initial.minute),
    );
    if (time == null) return;
    setState(() {
      _promisedAt = workshopWallTimeToUtcIso(
        DateTime(date.year, date.month, date.day, time.hour, time.minute),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final created = _created;
    return Scaffold(
      appBar: AppBar(
        title: Text(created == null ? 'Nueva orden' : 'Orden creada'),
      ),
      body: created != null ? _success(created) : _form(),
    );
  }

  // --- formulario ---

  Widget _form() {
    final theme = Theme.of(context);
    final partialCustomer = _submitter.savedCustomer;
    final partialVehicle = _submitter.savedVehicle;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Ingresá la patente y el motivo de la visita. El resto es opcional.',
                style: theme.textTheme.bodyMedium,
              ),
              if (partialCustomer != null || partialVehicle != null) ...[
                const SizedBox(height: 12),
                NoticeBanner(
                  [
                    'Ya guardamos parte de los datos.',
                    if (partialCustomer != null)
                      'Cliente creado: ${partialCustomer.fullName}.',
                    if (partialVehicle != null)
                      'Vehículo creado: ${partialVehicle.plate}.',
                    'Corregí lo que falta y volvé a tocar «Crear orden»: no se vuelve a crear lo que ya está guardado.',
                  ].join(' '),
                  tone: NoticeTone.warning,
                ),
              ],
              if (_formError != null) ...[
                const SizedBox(height: 12),
                NoticeBanner(_formError!, tone: NoticeTone.error),
              ],
              _title('Vehículo'),
              TextField(
                controller: _plate,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [_PlateFormatter()],
                onChanged: (_) => _onPlateChanged(),
                decoration: InputDecoration(
                  labelText: 'Patente',
                  helperText:
                      'Escribila y buscamos el vehículo automáticamente.',
                  errorText: _errors['plate'],
                ),
              ),
              const SizedBox(height: 12),
              ..._vehicleArea(),
              if (_found == null && _lookup == _Lookup.notFound) ...[
                _title('Cliente'),
                _customerSection(),
              ],
              _title('La visita'),
              ..._visitSection(),
              const SizedBox(height: 24),
            ],
          ),
        ),
        Material(
          elevation: 8,
          color: theme.colorScheme.surface,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  TextButton(
                    onPressed: _submitting ? null : () => context.pop(),
                    child: const Text('Cancelar'),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: _submitting ? null : _submit,
                      child: _submitting
                          ? const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                                SizedBox(width: 12),
                                Text('Creando…'),
                              ],
                            )
                          : const Text('Crear orden'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _vehicleArea() {
    final theme = Theme.of(context);
    switch (_lookup) {
      case _Lookup.idle:
        return const [];
      case _Lookup.searching:
        return const [
          Row(
            children: [
              SizedBox(
                height: 18,
                width: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 12),
              Text('Buscando el vehículo…'),
            ],
          ),
        ];
      case _Lookup.error:
        return [
          NoticeBanner(
            'No pudimos buscar la patente.',
            tone: NoticeTone.error,
            actionLabel: 'Reintentar',
            onAction: () => _lookupPlate(normalizePlate(_plate.text)),
          ),
        ];
      case _Lookup.notFound:
        return [
          const NoticeBanner(
            'Es un vehículo nuevo. No hay un vehículo con esa patente: completá los datos básicos para crearlo.',
          ),
          Row(
            children: [
              Expanded(child: _field(_brand, 'Marca', errorKey: 'brand')),
              const SizedBox(width: 12),
              Expanded(child: _field(_model, 'Modelo', errorKey: 'model')),
            ],
          ),
          SizedBox(
            width: 140,
            child: _field(
              _year,
              'Año',
              errorKey: 'year',
              keyboard: TextInputType.number,
              formatters: [FilteringTextInputFormatter.digitsOnly],
              maxLength: 4,
            ),
          ),
        ];
      case _Lookup.found:
        final v = _found!;
        final open = _openOrder;
        return [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Vehículo encontrado',
                    style: theme.textTheme.labelMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    v.description.isEmpty
                        ? v.plate
                        : '${v.plate} · ${v.description}',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(child: Text('Dueño: ${v.ownerName}')),
                      if (_ownerPhone != null) ...[
                        IconButton(
                          tooltip: 'Llamar',
                          icon: const Icon(Icons.call_outlined),
                          onPressed: () => callPhone(_ownerPhone!),
                        ),
                        IconButton(
                          tooltip: 'WhatsApp',
                          icon: const Icon(Icons.chat_outlined),
                          onPressed: () => openWhatsApp(_ownerPhone!),
                        ),
                      ],
                    ],
                  ),
                  if (_lastMileage != null)
                    Text(
                      'Último kilometraje registrado: ${formatMileage(_lastMileage!)} km',
                      style: theme.textTheme.bodySmall,
                    ),
                ],
              ),
            ),
          ),
          if (open != null) ...[
            const SizedBox(height: 8),
            NoticeBanner(
              'Este vehículo ya tiene una orden abierta. La orden ${formatWorkOrderNumber(open.number)} '
              'está en estado ${open.status.label}. Podés abrir otra igual.',
              tone: NoticeTone.warning,
              actionLabel: 'Ver orden ${formatWorkOrderNumber(open.number)}',
              onAction: () => context.push('/orders/${open.id}'),
            ),
          ],
        ];
    }
  }

  Widget _customerSection() {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Elegí un cliente existente o creá uno nuevo con nombre y teléfono.',
        ),
        const SizedBox(height: 8),
        SegmentedButton<CustomerMode>(
          segments: const [
            ButtonSegment(
              value: CustomerMode.existing,
              label: Text('Cliente existente'),
            ),
            ButtonSegment(
              value: CustomerMode.newCustomer,
              label: Text('Cliente nuevo'),
            ),
          ],
          selected: {_mode},
          onSelectionChanged: (s) => setState(() {
            _mode = s.first;
            _errors = {..._errors}
              ..remove('customer')
              ..remove('customerFullName')
              ..remove('customerPhone');
          }),
        ),
        const SizedBox(height: 12),
        if (_mode == CustomerMode.existing) ...[
          if (_picked != null)
            Card(
              child: ListTile(
                title: Text(_picked!.fullName),
                subtitle: _picked!.phone == null ? null : Text(_picked!.phone!),
                trailing: TextButton(
                  onPressed: _chooseCustomer,
                  child: const Text('Cambiar'),
                ),
              ),
            )
          else
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: _chooseCustomer,
              icon: const Icon(Icons.person_search_outlined),
              label: const Text('Elegir cliente'),
            ),
          if (_errors['customer'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _errors['customer']!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
        ] else ...[
          _field(
            _name,
            'Nombre completo',
            errorKey: 'customerFullName',
            capitalization: TextCapitalization.words,
          ),
          _field(
            _phone,
            'Teléfono',
            errorKey: 'customerPhone',
            keyboard: TextInputType.phone,
            helper: 'Por ejemplo 099 123 456.',
          ),
        ],
      ],
    );
  }

  Future<void> _chooseCustomer() async {
    final picked = await showCustomerPicker(context);
    if (picked != null && mounted) {
      setState(() {
        _picked = picked;
        _errors = {..._errors}..remove('customer');
      });
    }
  }

  List<Widget> _visitSection() {
    final theme = Theme.of(context);
    return [
      Text('Motivos frecuentes', style: theme.textTheme.labelMedium),
      const SizedBox(height: 4),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final chip in complaintChips)
            ActionChip(
              label: Text(chip),
              onPressed: () {
                _complaint.text = appendChip(_complaint.text, chip);
                _complaint.selection = TextSelection.collapsed(
                  offset: _complaint.text.length,
                );
                setState(() {});
              },
            ),
        ],
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _complaint,
        minLines: 3,
        maxLines: 6,
        textCapitalization: TextCapitalization.sentences,
        onChanged: (_) =>
            setState(() => _errors = {..._errors}..remove('complaint')),
        decoration: InputDecoration(
          labelText: 'Motivo de ingreso',
          helperText: 'Lo que cuenta el cliente. Tocá un motivo frecuente para agregarlo.',
          hintText: 'Ruido al frenar, no arranca en frío…',
          errorText: _errors['complaint'],
          alignLabelWithHint: true,
        ),
      ),
      const SizedBox(height: 12),
      _field(
        _mileage,
        'Kilometraje actual',
        errorKey: 'mileage',
        keyboard: TextInputType.number,
        formatters: [FilteringTextInputFormatter.digitsOnly],
        helper: _lastMileage == null
            ? 'Número entero, en kilómetros.'
            : 'Último registrado: ${formatMileage(_lastMileage!)} km',
      ),
      Text('Entrega prometida', style: theme.textTheme.labelMedium),
      const SizedBox(height: 4),
      Text(
        _promisedAt == null ? 'Sin fecha' : formatDateTime(_promisedAt!),
        style: theme.textTheme.bodyLarge,
      ),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          OutlinedButton(
            onPressed: () => setState(
              () => _promisedAt = promisedAtAtSix(DateTime.now().toUtc()),
            ),
            child: const Text('Hoy 18:00'),
          ),
          OutlinedButton(
            onPressed: () => setState(
              () => _promisedAt = promisedAtAtSix(
                DateTime.now().toUtc(),
                addDays: 1,
              ),
            ),
            child: const Text('Mañana 18:00'),
          ),
          OutlinedButton(
            onPressed: _pickPromisedAt,
            child: const Text('Elegir fecha y hora'),
          ),
          if (_promisedAt != null)
            TextButton(
              onPressed: () => setState(() => _promisedAt = null),
              child: const Text('Quitar fecha'),
            ),
        ],
      ),
      if (_members.isNotEmpty) ...[
        const SizedBox(height: 16),
        DropdownButtonFormField<String?>(
          initialValue: _assigneeId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Asignar a'),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('Sin asignar'),
            ),
            for (final m in _members)
              DropdownMenuItem<String?>(
                value: m.membershipId,
                child: Text(
                  m.role == null
                      ? m.fullName
                      : '${m.fullName} (${m.role!.label})',
                ),
              ),
          ],
          onChanged: (v) => setState(() => _assigneeId = v),
        ),
      ],
    ];
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? errorKey,
    TextInputType? keyboard,
    List<TextInputFormatter>? formatters,
    TextCapitalization capitalization = TextCapitalization.none,
    String? helper,
    int? maxLength,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: controller,
      keyboardType: keyboard,
      inputFormatters: formatters,
      textCapitalization: capitalization,
      maxLength: maxLength,
      onChanged: (_) => setState(() {
        if (errorKey != null) _errors = {..._errors}..remove(errorKey);
      }),
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        counterText: maxLength == null ? null : '',
        errorText: errorKey == null ? null : _errors[errorKey],
      ),
    ),
  );

  Widget _title(String t) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Text(t, style: Theme.of(context).textTheme.titleMedium),
  );

  // --- éxito ---

  Widget _success(SubmitSuccess c) {
    final theme = Theme.of(context);
    final order = c.created.order;
    final canReception = ref.read(canProvider(Perm.receptionWrite));
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Icon(
          Icons.check_circle_outline,
          size: 64,
          color: Color(0xFF166534),
        ),
        const SizedBox(height: 12),
        Text(
          'Orden ${formatWorkOrderNumber(order.number)} creada',
          style: theme.textTheme.headlineSmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          'El vehículo ${c.vehicle.plate} de ${c.customerName} ya está en el taller.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        if (c.created.mileageDecreased)
          const NoticeBanner(
            'El kilometraje es menor al último registrado de este vehículo. Se guardó igual; revisá que esté bien cargado.',
            tone: NoticeTone.warning,
          ),
        if (c.assignFailed)
          const NoticeBanner(
            'La orden se creó, pero no pudimos asignarla. Podés asignarla desde el detalle.',
            tone: NoticeTone.warning,
          ),
        const SizedBox(height: 8),
        if (canReception)
          FilledButton(
            onPressed: () => context.go('/orders/${order.id}?tab=reception'),
            child: const Text('Registrar recepción'),
          ),
        const SizedBox(height: 8),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
          ),
          onPressed: () => context.go('/orders/${order.id}'),
          child: const Text('Ver orden'),
        ),
        TextButton(onPressed: _another, child: const Text('Nueva orden')),
      ],
    );
  }
}
