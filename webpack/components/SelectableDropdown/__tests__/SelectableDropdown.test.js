import React from 'react';
import { render, fireEvent } from 'react-testing-lib-wrapper';

import SelectableDropdown from '../SelectableDropdown';

const type = 'Breakfast';

test('Can dynamically load options', async () => {
  const {
    rerender, queryByLabelText, getByRole,
  } = render(<SelectableDropdown
    items={[]}
    title={type}
    selected=""
    setSelected={jest.fn}
    placeholderText={type}
    loading
    error={false}
  />);
  expect(queryByLabelText(`${type} spinner`)).toBeInTheDocument();

  rerender(<SelectableDropdown
    items={['donut', 'croissant', 'bear claw']}
    title={type}
    selected=""
    setSelected={jest.fn}
    placeholderText={type}
    loading={false}
    error={false}
  />);
  expect(queryByLabelText(`${type} spinner`)).not.toBeInTheDocument();
  fireEvent.click(getByRole('button', { name: `select ${type}` }));
  expect(getByRole('option', { name: 'select donut' })).toBeInTheDocument();
  expect(getByRole('option', { name: 'select croissant' })).toBeInTheDocument();
  expect(getByRole('option', { name: 'select bear claw' })).toBeInTheDocument();
});


test('Can handle error', async () => {
  const { queryByLabelText } = render(<SelectableDropdown
    items={[]}
    title={type}
    selected=""
    setSelected={jest.fn}
    placeholderText={type}
    loading={false}
    error
  />);
  expect(queryByLabelText(`${type} error`)).toBeInTheDocument();
});
