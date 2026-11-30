export interface ToolCallSnapshot {
  name: string;
  args: string;
  result?: string;
  changed?: boolean;
}

export interface ProgressGuardOptions {
  maxNoProgressRounds: number;
  detectRepeatedTools: boolean;
}

export interface ProgressGuardResult {
  repeated: boolean;
  noProgress: boolean;
  fingerprint: string;
  repeatCount: number;
  /** Consecutive identical tool+args streak length (1 = first/new call). */
  consecutiveSame: number;
}

function stable(value: unknown): string {
  if (typeof value !== 'string') {
    return JSON.stringify(value) || '';
  }
  try {
    const parsed = JSON.parse(value);
    return JSON.stringify(parsed, Object.keys(parsed).sort());
  } catch {
    return value.trim().replace(/\s+/g, ' ');
  }
}

export function toolFingerprint(name: string, args: string): string {
  return `${name}:${stable(args)}`;
}

/**
 * Stall detector for Agent tool loops.
 * Only consecutive identical tool+args count toward pause — different reads/searches
 * (including different run_terminal commands) are treated as progress.
 */
export class ProgressGuard {
  private readonly seen = new Map<string, number>();
  private consecutiveSame = 0;
  private lastFingerprint = '';

  constructor(private readonly options: ProgressGuardOptions) {}

  observe(snapshot: ToolCallSnapshot): ProgressGuardResult {
    const fingerprint = toolFingerprint(snapshot.name, snapshot.args);
    const repeatCount = (this.seen.get(fingerprint) || 0) + 1;
    this.seen.set(fingerprint, repeatCount);
    const detect = this.options.detectRepeatedTools;
    const repeated = detect && repeatCount > 1;

    if (snapshot.changed) {
      // File mutation is clear progress — clear the stall streak.
      this.consecutiveSame = 0;
      this.lastFingerprint = fingerprint;
    } else if (detect && fingerprint === this.lastFingerprint) {
      this.consecutiveSame += 1;
    } else {
      // New fingerprint (different tool or args) = exploration, not a stall.
      this.consecutiveSame = 1;
      this.lastFingerprint = fingerprint;
    }

    const limit = Math.max(2, this.options.maxNoProgressRounds);
    return {
      repeated,
      // Require a true identical-call streak; never pause on first few unique probes.
      noProgress: detect && this.consecutiveSame >= limit,
      fingerprint,
      repeatCount,
      consecutiveSame: this.consecutiveSame,
    };
  }

  resetProgress(): void {
    this.consecutiveSame = 0;
    this.lastFingerprint = '';
  }
}
