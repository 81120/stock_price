import { useEffect, useState } from "react";

export interface PollingState<T> {
  data: T | null;
  error: string | null;
}

/** Poll [fetcher] immediately and every [intervalMs]; keep the last data on
 * error. Restarts when [fetcher] identity changes (range switch refetches). */
export function usePolling<T>(fetcher: () => Promise<T>, intervalMs: number): PollingState<T> {
  const [state, setState] = useState<PollingState<T>>({
    data: null,
    error: null,
  });

  useEffect(() => {
    let cancelled = false;
    const tick = async () => {
      try {
        const data = await fetcher();
        if (!cancelled) setState({ data, error: null });
      } catch (e) {
        if (!cancelled) {
          setState((s) => ({
            ...s,
            error: e instanceof Error ? e.message : String(e),
          }));
        }
      }
    };
    void tick();
    const id = setInterval(tick, intervalMs);
    return () => {
      cancelled = true;
      clearInterval(id);
    };
  }, [fetcher, intervalMs]);

  return state;
}
