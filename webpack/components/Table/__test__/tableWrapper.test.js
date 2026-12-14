import React, { useCallback, useState } from 'react';
import { STATUS } from 'foremanReact/constants';
import { renderWithRedux, fireEvent, screen } from 'react-testing-lib-wrapper';
import TableWrapper from '../TableWrapper';

jest.mock('foremanReact/components/SearchBar', () => () => null);

const Harness = () => {
  const [status, setStatus] = useState(STATUS.RESOLVED);
  const [searchQuery, setSearchQuery] = useState('');
  const fetchItems = useCallback(() => {
    setStatus(STATUS.PENDING);
    return { type: 'TEST_FETCH' };
  }, []);

  return (
    <>
      <button type="button" onClick={() => setStatus(STATUS.RESOLVED)}>resolve</button>
      <button type="button" onClick={() => setStatus(STATUS.PENDING)}>refetch</button>
      <button type="button" onClick={() => setSearchQuery('name = foo')}>search</button>
      <TableWrapper
        ouiaId="test-table"
        metadata={{
          page: 1, per_page: 20, subtotal: 1, selectable: 1,
        }}
        cells={[{ title: 'Name' }]}
        rows={[{ cells: ['cached-row'] }]}
        status={status}
        searchQuery={searchQuery}
        updateSearchQuery={setSearchQuery}
        fetchItems={fetchItems}
        autocompleteEndpoint="/katello/api/v2/content_views"
        emptyContentTitle="No rows"
        emptyContentBody="No rows body"
        emptySearchTitle="No matches"
        emptySearchBody="No matches body"
      />
    </>
  );
};

describe('TableWrapper stale-while-revalidate', () => {
  test('keeps cached rows visible during mount revalidation', () => {
    renderWithRedux(<Harness />);
    expect(screen.getByText('cached-row')).toBeInTheDocument();
    expect(screen.queryByText('Loading')).not.toBeInTheDocument();
  });

  test('hides cached rows when the search parameters change', () => {
    renderWithRedux(<Harness />);
    fireEvent.click(screen.getByText('search'));
    expect(screen.queryByText('cached-row')).not.toBeInTheDocument();
    expect(screen.getByText('Loading')).toBeInTheDocument();
  });

  test('allows cached rows again after a changed request resolves', () => {
    renderWithRedux(<Harness />);
    fireEvent.click(screen.getByText('search'));
    expect(screen.queryByText('cached-row')).not.toBeInTheDocument();
    fireEvent.click(screen.getByText('resolve'));
    fireEvent.click(screen.getByText('refetch'));
    expect(screen.getByText('cached-row')).toBeInTheDocument();
    expect(screen.queryByText('Loading')).not.toBeInTheDocument();
  });
});
