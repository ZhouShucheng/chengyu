import 'motion_binding.dart';
import 'motion_program.dart';
import 'motion_target.dart';
import 'motion_trigger.dart';

/// 一份完整 / 局部动画方案：程序库 + 绑定表。
class MotionProfile {
  const MotionProfile({
    this.programs = const <String, MotionProgram>{},
    this.bindings = const <String, MotionBinding>{},
  });

  final Map<String, MotionProgram> programs;

  /// key 为 [MotionBinding.key]。
  final Map<String, MotionBinding> bindings;

  bool get isEmpty => programs.isEmpty && bindings.isEmpty;
  bool get isNotEmpty => !isEmpty;

  MotionProgram? programById(String id) => programs[id];

  /// 用 overlay 覆盖同名程序与同 key 绑定（保留未覆盖项）。
  MotionProfile merge(MotionProfile overlay) {
    if (overlay.isEmpty) return this;
    if (isEmpty) return overlay;
    return MotionProfile(
      programs: Map.unmodifiable({...programs, ...overlay.programs}),
      bindings: Map.unmodifiable({...bindings, ...overlay.bindings}),
    );
  }

  MotionProfile copyWith({
    Map<String, MotionProgram>? programs,
    Map<String, MotionBinding>? bindings,
  }) => MotionProfile(
    programs: Map.unmodifiable(programs ?? this.programs),
    bindings: Map.unmodifiable(bindings ?? this.bindings),
  );

  MotionProfile withBinding(MotionBinding binding) =>
      copyWith(bindings: Map.unmodifiable({...bindings, binding.key: binding}));

  MotionProfile withoutBinding(String key) {
    final next = {...bindings}..remove(key);
    return copyWith(bindings: Map.unmodifiable(next));
  }

  MotionProfile withProgram(MotionProgram program) =>
      copyWith(programs: Map.unmodifiable({...programs, program.id: program}));

  MotionProfile withoutProgram(String programId) {
    final nextPrograms = {...programs}..remove(programId);
    final nextBindings = {
      for (final entry in bindings.entries)
        if (entry.value.programId != programId) entry.key: entry.value,
    };
    return MotionProfile(
      programs: Map.unmodifiable(nextPrograms),
      bindings: Map.unmodifiable(nextBindings),
    );
  }

  /// 查找某个触发器 / 目标 / match 的命中绑定并解析程序。
  ///
  /// 作用域更具体者优先；同一作用域精确 match 优先于通配绑定；
  /// `mode: add` 会与更低作用域的绑定按「下层在前、上层在后」叠层。
  MotionProgramResolution? resolve(
    MotionTriggerKind trigger, {
    MotionTarget? target,
    Map<String, String> match = const <String, String>{},
  }) {
    final scopes = <MotionTargetScope>[];
    void add(MotionTargetScope scope) {
      if (!scopes.contains(scope)) scopes.add(scope);
    }

    if (target != null) {
      for (final scope in target.scopes) {
        add(scope);
      }
    } else {
      final surface = match['surface'];
      if (surface != null) {
        add(MotionTargetScope(MotionScopeLevel.surface, surface));
      }
      add(const MotionTargetScope.global());
    }
    // 如果调用方没带 surface target，也自动补上 match 里的容器作用域。
    final matchSurface = match['surface'];
    if (matchSurface != null) {
      add(MotionTargetScope(MotionScopeLevel.surface, matchSurface));
    }
    add(const MotionTargetScope.global());

    return _resolveAt(trigger: trigger, scopes: scopes, index: 0, match: match);
  }

  MotionProgramResolution? _resolveAt({
    required MotionTriggerKind trigger,
    required List<MotionTargetScope> scopes,
    required int index,
    required Map<String, String> match,
  }) {
    for (var i = index; i < scopes.length; i += 1) {
      final binding = _bindingFor(
        trigger: trigger,
        scope: scopes[i],
        match: match,
      );
      if (binding == null) continue;
      final program = programs[binding.programId];
      if (program == null) continue;
      if (binding.mode == MotionBindingMode.add) {
        final lower = _resolveAt(
          trigger: trigger,
          scopes: scopes,
          index: i + 1,
          match: match,
        );
        if (lower == null) {
          return MotionProgramResolution(
            program: program,
            binding: binding,
            scope: scopes[i],
            chain: [binding],
          );
        }
        final merged = program.copyWith(
          id: '${lower.program.id}+${program.id}',
          name: lower.program.name == program.name
              ? program.name
              : '${lower.program.name} + ${program.name}',
          layers: [...lower.program.layers, ...program.layers],
          visual: program.visual ?? lower.program.visual,
        );
        return MotionProgramResolution(
          program: merged,
          binding: binding,
          scope: scopes[i],
          chain: [...lower.chain, binding],
        );
      }
      return MotionProgramResolution(
        program: program,
        binding: binding,
        scope: scopes[i],
        chain: [binding],
      );
    }
    return null;
  }

  MotionBinding? _bindingFor({
    required MotionTriggerKind trigger,
    required MotionTargetScope scope,
    required Map<String, String> match,
  }) {
    if (match.isNotEmpty) {
      final exact =
          bindings[bindingKey(trigger: trigger, scope: scope, match: match)];
      if (exact != null) return exact;
    }
    return bindings[bindingKey(trigger: trigger, scope: scope)];
  }

  Map<String, dynamic> toJson() => {
    'programs': [for (final program in programs.values) program.toJson()],
    'bindings': [for (final binding in bindings.values) binding.toJson()],
  };

  static MotionProfile fromJson(Object? raw) {
    if (raw is! Map) return const MotionProfile();
    final programs = <String, MotionProgram>{};
    final rawPrograms = raw['programs'];
    if (rawPrograms is List) {
      for (final item in rawPrograms) {
        final program = MotionProgram.fromJson(item);
        if (program != null) programs[program.id] = program;
      }
    } else if (rawPrograms is Map) {
      rawPrograms.forEach((key, value) {
        if (value is! Map) return;
        final map = Map<String, Object?>.from(value);
        map.putIfAbsent('id', () => '$key');
        map.putIfAbsent('name', () => '$key');
        final program = MotionProgram.fromJson(map);
        if (program != null) programs[program.id] = program;
      });
    }
    final bindings = <String, MotionBinding>{};
    final rawBindings = raw['bindings'];
    if (rawBindings is List) {
      for (final item in rawBindings) {
        final binding = MotionBinding.fromJson(item);
        if (binding != null) bindings[binding.key] = binding;
      }
    } else if (rawBindings is Map) {
      rawBindings.forEach((key, value) {
        if (value is! Map) return;
        final binding = MotionBinding.fromJson(value);
        if (binding != null) bindings[binding.key] = binding;
      });
    }
    return MotionProfile(
      programs: Map.unmodifiable(programs),
      bindings: Map.unmodifiable(bindings),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! MotionProfile) return false;
    if (programs.length != other.programs.length ||
        bindings.length != other.bindings.length) {
      return false;
    }
    // 内容比较：程序与绑定通过 JSON / key 比较，避免 ThemeTokens 重建误判。
    for (final entry in bindings.entries) {
      final otherBinding = other.bindings[entry.key];
      if (otherBinding == null ||
          otherBinding.programId != entry.value.programId ||
          otherBinding.mode != entry.value.mode) {
        return false;
      }
    }
    for (final entry in programs.entries) {
      final otherProgram = other.programs[entry.key];
      if (otherProgram == null) return false;
      if (otherProgram.name != entry.value.name ||
          otherProgram.tier != entry.value.tier ||
          otherProgram.durationMs != entry.value.durationMs ||
          otherProgram.curveKey != entry.value.curveKey ||
          otherProgram.steps != entry.value.steps ||
          otherProgram.strength != entry.value.strength ||
          otherProgram.menuMorph != entry.value.menuMorph ||
          otherProgram.visual != entry.value.visual ||
          otherProgram.layers.length != entry.value.layers.length) {
        return false;
      }
      for (var i = 0; i < entry.value.layers.length; i += 1) {
        final a = entry.value.layers[i];
        final b = otherProgram.layers[i];
        if (a.effect != b.effect ||
            a.start != b.start ||
            a.end != b.end ||
            a.params.length != b.params.length) {
          return false;
        }
        for (final param in a.params.entries) {
          if (b.params[param.key] != param.value) return false;
        }
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(programs.keys),
    Object.hashAllUnordered(bindings.keys),
  );
}

/// 解析结果：命中的程序、绑定、作用域以及叠加链。
class MotionProgramResolution {
  const MotionProgramResolution({
    required this.program,
    required this.binding,
    required this.scope,
    required this.chain,
  });

  final MotionProgram program;
  final MotionBinding binding;
  final MotionTargetScope scope;
  final List<MotionBinding> chain;
}
