import React from 'react';
import { render, renderWithRedux, fireEvent, patientlyWaitFor } from 'react-testing-lib-wrapper';
import { nockInstance } from '../../test-utils/nockWrapper';
import ActivationKeysSearch from './index';

const setupHostgroupParameters = () => {
  const hostgroupForm = (
    <>
      <select id="hostgroup_organization_ids" defaultValue="1">
        <option value="1">Organization 1</option>
      </select>
      <div id="parameters">
        <button type="button" className="btn-primary" direction="prepend">Add Parameter</button>
      </div>
    </>
  );
  const { container } = render(hostgroupForm);
  const parameters = container.querySelector('#parameters');

  // Foreman's legacy Add Parameter handler inserts the fields synchronously.
  parameters.querySelector('button').addEventListener('click', () => {
    const row = document.createElement('div');
    row.className = 'fields';
    const nameInput = document.createElement('input');
    nameInput.type = 'text';
    nameInput.name = 'parameter[name]';
    const destroyInput = document.createElement('input');
    destroyInput.type = 'hidden';
    destroyInput.name = 'parameter[_destroy]';
    destroyInput.value = 'false';
    row.append(nameInput, document.createElement('textarea'), destroyInput);
    parameters.prepend(row);
  });

  return parameters;
};

describe('ActivationKeysSearch', () => {
  let parameters;
  let activationKeysScope;

  beforeEach(() => {
    parameters = setupHostgroupParameters();

    activationKeysScope = nockInstance
      .get('/katello/api/v2/activation_keys')
      .query({ organization_id: '1', full_result: 'true' })
      .reply(200, {
        results: [
          { id: 1, name: 'key-one' },
          { id: 2, name: 'key-two' },
        ],
      });
  });

  afterEach(() => {
    activationKeysScope.done();
  });

  it('renders without crashing', async () => {
    const { getByText, getByRole } = renderWithRedux(<ActivationKeysSearch />, {});
    expect(getByText('Activation Key information')).toBeInTheDocument();
    const input = getByRole('combobox', { name: 'Activation keys' });
    await patientlyWaitFor(() => expect(input).toBeEnabled());
  });

  it('stores multiple activation keys in a single new hostgroup parameter', async () => {
    const { getByRole, findByRole } = renderWithRedux(<ActivationKeysSearch />, {});
    const input = getByRole('combobox', { name: 'Activation keys' });
    await patientlyWaitFor(() => expect(input).toBeEnabled());
    const toggle = getByRole('button', { name: 'Activation keys menu toggle' });
    expect(parameters.querySelectorAll('.fields')).toHaveLength(0);

    fireEvent.click(toggle);
    fireEvent.click(await findByRole('option', { name: 'key-one' }));
    expect(parameters.querySelectorAll('.fields')).toHaveLength(1);
    expect(parameters.querySelector('textarea')).toHaveValue('key-one');

    fireEvent.click(toggle);
    fireEvent.click(await findByRole('option', { name: 'key-two' }));
    expect(parameters.querySelectorAll('.fields')).toHaveLength(1);
    expect(parameters.querySelector('input[name$="[name]"]')).toHaveValue('kt_activation_keys');
    expect(parameters.querySelector('textarea')).toHaveValue('key-one,key-two');
    expect(parameters.querySelector('input[name$="[_destroy]"]')).toHaveValue('0');
  });
});
