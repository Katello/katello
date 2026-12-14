import React from 'react';
import { STATUS } from 'foremanReact/constants';
import { render, screen } from 'react-testing-lib-wrapper';
import { Thead, Tbody, Tr, Th, Td } from '@patternfly/react-table';
import MainTable from '../MainTable';

const tableProps = {
  cells: [{ title: 'Name' }],
  rows: [{ cells: ['cached-row'] }],
  emptyContentTitle: 'No rows',
  emptyContentBody: 'No rows body',
  emptySearchTitle: 'No matches',
  emptySearchBody: 'No matches body',
};

describe('MainTable stale-while-revalidate', () => {
  test('renders cached rows instead of the spinner while revalidating', () => {
    render(<MainTable status={STATUS.PENDING} {...tableProps} />);
    expect(screen.getByText('cached-row')).toBeInTheDocument();
    expect(screen.queryByText('Loading')).not.toBeInTheDocument();
  });

  test('shows the spinner when pending without rows', () => {
    render(<MainTable status={STATUS.PENDING} {...tableProps} rows={[]} />);
    expect(screen.getByText('Loading')).toBeInTheDocument();
  });

  test('renders composable content instead of the spinner while revalidating', () => {
    const table = (
      <MainTable
        status={STATUS.PENDING}
        rowsCount={1}
        {...tableProps}
      >
        <Thead><Tr><Th>Name</Th></Tr></Thead>
        <Tbody><Tr><Td>cached-row</Td></Tr></Tbody>
      </MainTable>
    );
    render(table);
    expect(screen.getByText('cached-row')).toBeInTheDocument();
    expect(screen.queryByText('Loading')).not.toBeInTheDocument();
  });

  test('renders rows when resolved', () => {
    render(<MainTable status={STATUS.RESOLVED} {...tableProps} />);
    expect(screen.getByText('cached-row')).toBeInTheDocument();
  });
});
