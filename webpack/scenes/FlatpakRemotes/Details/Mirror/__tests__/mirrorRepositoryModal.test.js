import React from 'react';
import { Route } from 'react-router-dom';
import { renderWithRedux, patientlyWaitFor } from 'react-testing-lib-wrapper';
import { fireEvent } from '@testing-library/react';
import { nockInstance, assertNockRequest } from '../../../../../test-utils/nockWrapper';
import api from '../../../../../services/api';
import FlatpakRemoteDetails from '../../FlatpakRemoteDetails';
import FLATPAK_REMOTES_KEY from '../../../FlatpakRemotesConstants';
import frDetailData from '../../__tests__/flatpakRemoteDetails.fixtures.json';

const withFRRoute = component => <Route path="/flatpak_remotes/:id([0-9]+)">{component}</Route>;

const renderOptions = {
  apiNamespace: `${FLATPAK_REMOTES_KEY}_1`,
  routerParams: {
    initialEntries: [{ pathname: '/flatpak_remotes/1' }],
    initialIndex: 1,
  },
};

const frDetailsPath = api.getApiUrl('/flatpak_remotes/1');
const repoApiUrl = api.getApiUrl('/flatpak_remotes/1/flatpak_remote_repositories');

test('Can open mirror repository modal', async () => {
  const frDetailsScope = nockInstance
    .get(frDetailsPath)
    .query(true)
    .reply(200, frDetailData)
    .persist();

  const scopeRepos = nockInstance
    .get(repoApiUrl)
    .query(true)
    .times(2)
    .reply(200, {
      results: frDetailData.repositories,
      subtotal: frDetailData.repositories.length,
      page: 1,
      per_page: 20,
    });

  const productAutocompleteScope = nockInstance
    .get(api.getApiUrl('/products/auto_complete_name'))
    .query(true)
    .reply(200, ['Product1', 'Product2', 'Product3']);

  const flatpakRepoAutocompleteScope = nockInstance
    .get(api.getApiUrl('/flatpak_remote_repositories/auto_complete_search'))
    .query(true)
    .reply(200, []);

  const repoDetailsScope = nockInstance
    .get(api.getApiUrl('/flatpak_remote_repositories/1'))
    .query(true)
    .reply(200, {
      ...frDetailData.repositories[0],
      repository_dependencies: [],
    });

  const {
    getByText, getByRole, queryByText, unmount,
  } = renderWithRedux(
    withFRRoute(<FlatpakRemoteDetails />),
    renderOptions,
  );

  await patientlyWaitFor(() => {
    expect(getByText(frDetailData.repositories[0].name)).toBeInTheDocument();
  });

  await patientlyWaitFor(() => {
    // The repositories table is fetched twice; wait until the second response is rendered
    expect(nockInstance.pendingMocks().filter(mock => mock.includes(repoApiUrl))).toHaveLength(0);
    expect(queryByText('Loading')).not.toBeInTheDocument();
    expect(getByText('Mirror', {
      selector: '[data-ouia-component-id="mirror-button-1"] span',
    })).toBeInTheDocument();
  });

  fireEvent.click(getByText('Mirror', {
    selector: '[data-ouia-component-id="mirror-button-1"] span',
  }));

  await patientlyWaitFor(() => {
    expect(getByRole('textbox')).toBeInTheDocument();
    expect(getByText('Mirror', {
      selector: '[data-ouia-component-id="confirm-mirror-btn"] span',
    })).toBeInTheDocument();
  });

  unmount();
  frDetailsScope.persist(false);

  assertNockRequest(frDetailsScope);
  assertNockRequest(scopeRepos);
  assertNockRequest(productAutocompleteScope);
  assertNockRequest(flatpakRepoAutocompleteScope);
  assertNockRequest(repoDetailsScope);
});

test('Can successfully mirror a repository', async () => {
  const selectedRepo = frDetailData.repositories[0];
  const productName = 'Product1';

  const frDetailsScope = nockInstance
    .get(frDetailsPath)
    .query(true)
    .reply(200, frDetailData)
    .persist();

  const scopeRepos = nockInstance
    .get(repoApiUrl)
    .query(true)
    .times(3)
    .reply(200, {
      results: frDetailData.repositories,
      subtotal: frDetailData.repositories.length,
      page: 1,
      per_page: 20,
    });

  const productAutocompleteScope = nockInstance
    .get(api.getApiUrl('/products/auto_complete_name'))
    .query(true)
    .reply(200, ['Product1', 'Product2', 'Product3']);

  const flatpakRepoAutocompleteScope = nockInstance
    .get(api.getApiUrl('/flatpak_remote_repositories/auto_complete_search'))
    .query(true)
    .reply(200, []);

  const repoDetailsScope = nockInstance
    .get(api.getApiUrl('/flatpak_remote_repositories/1'))
    .query(true)
    .reply(200, {
      ...frDetailData.repositories[0],
      repository_dependencies: [],
    });

  const mirrorScope = nockInstance
    .post(api.getApiUrl(`/flatpak_remote_repositories/${selectedRepo.id}/mirror`), {
      product_name: productName,
      organization_id: 1,
    })
    .reply(200, { task_id: 'mirror-task-123' });

  const { getByText, getByRole, unmount } = renderWithRedux(
    withFRRoute(<FlatpakRemoteDetails />),
    renderOptions,
  );

  await patientlyWaitFor(() => {
    expect(getByText(selectedRepo.name)).toBeInTheDocument();
  });

  await patientlyWaitFor(() => {
    expect(getByText('Mirror', {
      selector: '[data-ouia-component-id="mirror-button-1"] span',
    })).toBeInTheDocument();
  });


  fireEvent.click(getByText('Mirror', {
    selector: '[data-ouia-component-id="mirror-button-1"] span',
  }));

  await patientlyWaitFor(() => {
    expect(getByText('Mirror Repository')).toBeInTheDocument();
  });

  const productInput = getByRole('textbox');
  fireEvent.change(productInput, { target: { value: productName } });

  await patientlyWaitFor(() => {
    expect(getByText('Mirror', {
      selector: '[data-ouia-component-id="confirm-mirror-btn"] span',
    })).toBeInTheDocument();
  });

  fireEvent.click(getByText('Mirror', {
    selector: '[data-ouia-component-id="confirm-mirror-btn"] span',
  }));

  await patientlyWaitFor(() => {
    assertNockRequest(mirrorScope);
  });

  unmount();
  frDetailsScope.persist(false);

  assertNockRequest(frDetailsScope);
  assertNockRequest(scopeRepos);
  assertNockRequest(productAutocompleteScope);
  assertNockRequest(flatpakRepoAutocompleteScope);
  assertNockRequest(repoDetailsScope);
});
