import { useEffect, useState } from 'react';
import { api, type History, type HistoryVersion, type Result } from './api';
import { Status } from './Status';

/** The data fields compared between versions. Version and Changed at differ in
 * every version, so they are never highlighted. */
const DIFF_FIELDS = ['site', 'os', 'owner_user_id', 'hostname', 'kind'] as const;
type DiffField = (typeof DIFF_FIELDS)[number];

/** The data fields whose raw value differs from the previous version shown. The
 * oldest version (no previous one) has none. */
export function changedFields(
  previous: HistoryVersion | undefined,
  current: HistoryVersion,
): Set<DiffField> {
  if (previous === undefined) return new Set();
  return new Set(DIFF_FIELDS.filter((f) => previous[f] !== current[f]));
}

/** The version table of an asset, read from the lake (spec §14.1). It reloads
 * when the card sees a new version. */
export function HistoryTable({ id, version }: { id: string; version: number }) {
  const [result, setResult] = useState<Result<History> | null>(null);

  useEffect(() => {
    let cancelled = false;
    api.history(id).then((r) => {
      if (!cancelled) setResult(r);
    });
    return () => {
      cancelled = true;
    };
  }, [id, version]);

  if (result === null) return <Status kind="loading">Loading history…</Status>;
  if (result.kind === 'not_found')
    return <Status kind="empty">No history found for {id} (not found).</Status>;
  if (result.kind === 'error')
    return <Status kind="error">Could not load the history: {result.message}</Status>;
  if (result.data.versions.length === 0) return <Status kind="empty">No versions yet.</Status>;

  return (
    <table className="history">
      <caption>History of {id}</caption>
      <thead>
        <tr>
          <th>Version</th>
          <th>Site</th>
          <th>OS</th>
          <th>Owner</th>
          <th>Hostname</th>
          <th>Kind</th>
          <th>Changed at</th>
        </tr>
      </thead>
      <tbody>
        {result.data.versions.map((v, i, versions) => {
          // The explorer returns the versions in ascending order (spec §13.3).
          const changed = changedFields(versions[i - 1], v);
          const cls = (f: DiffField) => (changed.has(f) ? 'changed' : undefined);
          return (
            <tr key={v.version}>
              <td>{v.version}</td>
              <td className={cls('site')}>{v.site}</td>
              <td className={cls('os')}>{v.os}</td>
              <td className={cls('owner_user_id')}>{v.owner_user_id ?? 'Unassigned'}</td>
              <td className={cls('hostname')}>{v.hostname}</td>
              <td className={cls('kind')}>{v.kind}</td>
              <td>
                <time dateTime={v.changed_at}>{v.changed_at}</time>
              </td>
            </tr>
          );
        })}
      </tbody>
    </table>
  );
}
