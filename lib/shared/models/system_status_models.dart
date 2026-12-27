/// Read-only server status snapshot returned by `GET /api/v1/system/status`.
///
/// Contains Zdir runtime metadata, host environment, CPU/load/memory telemetry
/// (automatically scoped to container cgroup limits when deployed in Docker),
/// Zdir process memory, managed extension services, and mounted disk usage.
class SystemStatusSnapshot {
  const SystemStatusSnapshot({
    required this.version,
    required this.goVersion,
    required this.startedAtRaw,
    required this.startedAt,
    required this.uptimeSeconds,
    required this.host,
    this.cpu,
    this.load,
    this.memory,
    this.process,
    this.services = const [],
    this.disks = const [],
  });

  final String version;
  final String goVersion;
  final String startedAtRaw;
  final DateTime? startedAt;
  final int uptimeSeconds;
  final SystemHostInfo host;
  final SystemCpuInfo? cpu;
  final SystemLoadInfo? load;
  final SystemMemoryInfo? memory;
  final SystemProcessInfo? process;
  final List<SystemManagedServiceInfo> services;
  final List<SystemDiskInfo> disks;

  factory SystemStatusSnapshot.fromJson(Map<String, dynamic> json) {
    final startedRaw = json['started_at'] as String? ?? '';
    final rawHost = json['host'];
    final rawCpu = json['cpu'];
    final rawLoad = json['load'];
    final rawMemory = json['memory'];
    final rawProcess = json['process'];
    final rawServices = json['services'];
    final rawDisks = json['disks'];

    return SystemStatusSnapshot(
      version: json['version'] as String? ?? '',
      goVersion: json['go_version'] as String? ?? '',
      startedAtRaw: startedRaw,
      startedAt: startedRaw.isNotEmpty ? DateTime.tryParse(startedRaw) : null,
      uptimeSeconds: _readInt(json['uptime_seconds']),
      host: rawHost is Map<String, dynamic>
          ? SystemHostInfo.fromJson(rawHost)
          : const SystemHostInfo(),
      cpu: rawCpu is Map<String, dynamic>
          ? SystemCpuInfo.fromJson(rawCpu)
          : null,
      load: rawLoad is Map<String, dynamic>
          ? SystemLoadInfo.fromJson(rawLoad)
          : null,
      memory: rawMemory is Map<String, dynamic>
          ? SystemMemoryInfo.fromJson(rawMemory)
          : null,
      process: rawProcess is Map<String, dynamic>
          ? SystemProcessInfo.fromJson(rawProcess)
          : null,
      services: rawServices is List
          ? rawServices
              .whereType<Map<String, dynamic>>()
              .map(SystemManagedServiceInfo.fromJson)
              .toList(growable: false)
          : const [],
      disks: rawDisks is List
          ? rawDisks
              .whereType<Map<String, dynamic>>()
              .map(SystemDiskInfo.fromJson)
              .toList(growable: false)
          : const [],
    );
  }
}

/// Host or container OS and CPU hardware metadata.
class SystemHostInfo {
  const SystemHostInfo({
    this.os = '',
    this.osName = '',
    this.osVersion = '',
    this.kernelVersion = '',
    this.arch = '',
    this.cpuCores = 0,
    this.cpuModel = '',
  });

  final String os;
  final String osName;
  final String osVersion;
  final String kernelVersion;
  final String arch;
  final int cpuCores;
  final String cpuModel;

  /// Human-readable OS label combining name and version when available.
  String get displayOs {
    final name = osName.trim().isNotEmpty ? osName.trim() : os.trim();
    final ver = osVersion.trim();
    if (name.isEmpty) return '-';
    if (ver.isEmpty || name.contains(ver)) return name;
    return '$name $ver';
  }

  factory SystemHostInfo.fromJson(Map<String, dynamic> json) {
    return SystemHostInfo(
      os: json['os'] as String? ?? '',
      osName: json['os_name'] as String? ?? '',
      osVersion: json['os_version'] as String? ?? '',
      kernelVersion: json['kernel_version'] as String? ?? '',
      arch: json['arch'] as String? ?? '',
      cpuCores: _readInt(json['cpu_cores']),
      cpuModel: json['cpu_model'] as String? ?? '',
    );
  }
}

/// Real-time CPU utilization snapshot scoped to `host` or `container`.
class SystemCpuInfo {
  const SystemCpuInfo({
    required this.scope,
    required this.usagePercent,
    required this.cores,
    this.limitCores = 0,
  });

  final String scope;
  final double usagePercent;
  final int cores;
  final double limitCores;

  bool get isContainerScope => scope == 'container';

  factory SystemCpuInfo.fromJson(Map<String, dynamic> json) {
    return SystemCpuInfo(
      scope: json['scope'] as String? ?? 'host',
      usagePercent: _readDouble(json['usage_percent']).clamp(0.0, 100.0),
      cores: _readInt(json['cores']),
      limitCores: _readDouble(json['limit_cores']),
    );
  }
}

/// Linux 1/5/15-minute load averages (host perspective).
class SystemLoadInfo {
  const SystemLoadInfo({
    required this.load1,
    required this.load5,
    required this.load15,
  });

  final double load1;
  final double load5;
  final double load15;

  factory SystemLoadInfo.fromJson(Map<String, dynamic> json) {
    return SystemLoadInfo(
      load1: _readDouble(json['load1']),
      load5: _readDouble(json['load5']),
      load15: _readDouble(json['load15']),
    );
  }
}

/// Memory utilization snapshot scoped to `host` or `container` cgroup limits.
class SystemMemoryInfo {
  const SystemMemoryInfo({
    required this.scope,
    required this.total,
    required this.used,
    required this.available,
    required this.usedPercent,
  });

  final String scope;
  final int total;
  final int used;
  final int available;
  final double usedPercent;

  bool get isContainerScope => scope == 'container';

  factory SystemMemoryInfo.fromJson(Map<String, dynamic> json) {
    return SystemMemoryInfo(
      scope: json['scope'] as String? ?? 'host',
      total: _readInt(json['total']),
      used: _readInt(json['used']),
      available: _readInt(json['available']),
      usedPercent: _readDouble(json['used_percent']).clamp(0.0, 100.0),
    );
  }
}

/// Zdir server process memory footprint and Go runtime summary.
class SystemProcessInfo {
  const SystemProcessInfo({
    required this.rss,
    required this.rssPercent,
    required this.heapAlloc,
    required this.goroutines,
  });

  final int rss;
  final double rssPercent;
  final int heapAlloc;
  final int goroutines;

  factory SystemProcessInfo.fromJson(Map<String, dynamic> json) {
    return SystemProcessInfo(
      rss: _readInt(json['rss']),
      rssPercent: _readDouble(json['rss_percent']).clamp(0.0, 100.0),
      heapAlloc: _readInt(json['heap_alloc']),
      goroutines: _readInt(json['goroutines']),
    );
  }
}

/// Managed extension service process telemetry (`downloads`, `transfers`, `tunnel`).
class SystemManagedServiceInfo {
  const SystemManagedServiceInfo({
    required this.id,
    required this.state,
    required this.processCount,
    required this.rss,
  });

  final String id;
  final String state;
  final int processCount;
  final int rss;

  bool get isRunning => state == 'running';

  factory SystemManagedServiceInfo.fromJson(Map<String, dynamic> json) {
    return SystemManagedServiceInfo(
      id: json['id'] as String? ?? '',
      state: json['state'] as String? ?? 'unavailable',
      processCount: _readInt(json['process_count']),
      rss: _readInt(json['rss']),
    );
  }
}

/// Mounted filesystem capacity snapshot.
class SystemDiskInfo {
  const SystemDiskInfo({
    required this.mountPoint,
    required this.device,
    required this.fsType,
    required this.total,
    required this.used,
    required this.available,
    required this.usedPercent,
  });

  final String mountPoint;
  final String device;
  final String fsType;
  final int total;
  final int used;
  final int available;
  final double usedPercent;

  factory SystemDiskInfo.fromJson(Map<String, dynamic> json) {
    return SystemDiskInfo(
      mountPoint: json['mount_point'] as String? ?? '/',
      device: json['device'] as String? ?? '',
      fsType: json['fs_type'] as String? ?? '',
      total: _readInt(json['total']),
      used: _readInt(json['used']),
      available: _readInt(json['available']),
      usedPercent: _readDouble(json['used_percent']).clamp(0.0, 100.0),
    );
  }
}

int _readInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

double _readDouble(Object? value) {
  if (value is double) return value;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0.0;
  return 0.0;
}
