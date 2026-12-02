import { render, screen, within } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import type { History, HistoryVersion } from './api';
import { HistoryTable } from './HistoryTable';

const COLUMNS = ['Version', 'Site', 'OS', 'Owner', 'Hostname', 'Kind', 'Changed at'] as const;
const DATA_COLUMNS = ['Site', 'OS', 'Owner', 'Hostname', 'Kind'] as const;
type Column = (typeof COLUMNS)[number];

function version(n: number, patch: Partial<HistoryVersion> = {}): HistoryVersion {
  return {
    version: n,
    hostname: 'lt-0042.acme.local',
    kind: 'LAPTOP',
    os: 'Windows 11',
    site: 'Alicante',
    owner_user_id: 'U-0117',
    changed_at: `2026-11-${10 + n}T10:14:03.120Z`,
    ...patch,
  };
}

async function renderHistory(versions: HistoryVersion[]) {
  const body: History = { id: 'LT-0042', versions };
  vi.stubGlobal(
    'fetch',
    vi.fn(
      async () =>
        new Response(JSON.stringify(body), {
          status: 200,
          headers: { 'Content-Type': 'application/json' },
        }),
    ),
  );
  render(<HistoryTable id="LT-0042" version={versions.length} />);
  await screen.findByRole('table');
  // Row 0 is the header row; the data rows follow in the order the API returned.
  return screen.getAllByRole('row').slice(1);
}

function changedColumns(row: HTMLElement): Column[] {
  return within(row)
    .getAllByRole('cell')
    .flatMap((cell, i) => (cell.classList.contains('changed') ? [COLUMNS[i]] : []));
}

describe('HistoryTable', () => {
  it('highlights only the fields that changed from the previous version', async () => {
    const rows = await renderHistory([
      version(5),
      version(6, { site: 'Madrid' }),
      version(7, { site: 'Madrid', os: 'Windows 10', hostname: 'lt-0042b.acme.local' }),
      version(8, {
        site: 'Madrid',
        os: 'Windows 10',
        hostname: 'lt-0042b.acme.local',
        kind: 'DESKTOP',
      }),
      version(9, {
        site: 'Madrid',
        os: 'Windows 10',
        hostname: 'lt-0042b.acme.local',
        kind: 'DESKTOP',
      }),
    ]);

    expect(rows).toHaveLength(5);
    expect(changedColumns(rows[1])).toEqual(['Site']);
    expect(changedColumns(rows[2])).toEqual(['OS', 'Hostname']);
    expect(changedColumns(rows[3])).toEqual(['Kind']);
    // Nothing differs from v8: nothing is highlighted.
    expect(changedColumns(rows[4])).toEqual([]);

    // Version and Changed at differ in every row and are never highlighted.
    for (const row of rows) {
      const cells = within(row).getAllByRole('cell');
      expect(cells[COLUMNS.indexOf('Version')]).not.toHaveClass('changed');
      expect(cells[COLUMNS.indexOf('Changed at')]).not.toHaveClass('changed');
    }
    // Only the five data columns can ever carry the class.
    for (const row of rows) {
      for (const column of changedColumns(row)) expect(DATA_COLUMNS).toContain(column);
    }
  });

  it('highlights nothing in the oldest version', async () => {
    const rows = await renderHistory([version(5), version(6, { site: 'Madrid' })]);

    expect(changedColumns(rows[0])).toEqual([]);
    expect(changedColumns(rows[1])).toEqual(['Site']);
  });

  it('highlights nothing for a history of a single version', async () => {
    const rows = await renderHistory([version(1)]);

    expect(rows).toHaveLength(1);
    expect(changedColumns(rows[0])).toEqual([]);
  });

  it('highlights an owner that becomes unassigned or assigned', async () => {
    const rows = await renderHistory([
      version(5),
      version(6, { owner_user_id: null }),
      version(7, { owner_user_id: null }),
      version(8, { owner_user_id: 'U-0117' }),
    ]);

    expect(changedColumns(rows[1])).toEqual(['Owner']);
    expect(rows[1]).toHaveTextContent('Unassigned');
    expect(changedColumns(rows[2])).toEqual([]);
    expect(changedColumns(rows[3])).toEqual(['Owner']);
  });
});
