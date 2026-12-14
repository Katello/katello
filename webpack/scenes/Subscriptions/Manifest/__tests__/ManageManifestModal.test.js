import React from 'react';
import { Provider } from 'react-redux';
import { render, screen, fireEvent } from '@testing-library/react';
import { createTestStore } from 'foremanReact/common/rtlTestHelpers';
import { i18nProviderWrapperFactory } from 'foremanReact/common/i18nProviderWrapperFactory';
import ManageManifestModal from '../ManageManifestModal';

const defaultProps = {
  isOpen: true,
  loadManifestHistory: jest.fn(),
  getContentCredentials: jest.fn(),
  loadOrganization: jest.fn(),
  closeModal: jest.fn(),
  upload: jest.fn(),
  refresh: jest.fn(),
  delete: jest.fn(),
  manifestHistory: { loading: false, results: [] },
  organization: {},
  disableManifestActions: false,
  disabledReason: '',
  canImportManifest: true,
  canDeleteManifest: true,
  isManifestImported: false,
  canEditOrganizations: true,
  taskInProgress: false,
  manifestActionStarted: false,
  contentCredentials: [],
};

const tabInteractionProps = {
  canImportManifest: false,
  canDeleteManifest: true,
  canEditOrganizations: true,
  isManifestImported: true,
};

// Not renderWithStoreAndI18n: it puts the providers in the UI tree, so rerender would drop them.
const renderModal = (props = {}) => {
  const store = createTestStore();
  const IntlWrapper = i18nProviderWrapperFactory(new Date(), 'UTC')(({ children }) => children);
  // eslint-disable-next-line react/prop-types
  const Wrapper = ({ children }) => (
    <Provider store={store}>
      <IntlWrapper>{children}</IntlWrapper>
    </Provider>
  );
  const renderResult = render(
    <ManageManifestModal {...defaultProps} {...props} />,
    { wrapper: Wrapper },
  );

  const rerenderModal = (newProps = {}) => {
    renderResult.rerender(<ManageManifestModal {...defaultProps} {...newProps} />);
  };

  return { ...renderResult, store, rerenderModal };
};

describe('ManageManifestModal', () => {
  it('shows loading state for manifest history', () => {
    renderModal({
      canImportManifest: false,
      canDeleteManifest: false,
      canEditOrganizations: false,
      manifestHistory: { loading: true, results: [] },
    });

    expect(screen.getByText('Loading')).toBeInTheDocument();
  });

  it('shows empty state when manifest history is empty', () => {
    renderModal({
      canImportManifest: false,
      canDeleteManifest: false,
      canEditOrganizations: false,
    });

    expect(screen.getByText(/There is no manifest history to display/)).toBeInTheDocument();
  });

  it('renders manifest history table columns and rows', () => {
    renderModal({
      canImportManifest: false,
      canDeleteManifest: false,
      canEditOrganizations: false,
      manifestHistory: {
        loading: false,
        results: [
          {
            status: 'success',
            statusMessage: 'Manifest imported',
            created: '2024-01-01 12:00:00',
          },
        ],
      },
    });

    expect(screen.getByText('Status')).toBeInTheDocument();
    expect(screen.getByText('Message')).toBeInTheDocument();
    expect(screen.getByText('Timestamp')).toBeInTheDocument();
    expect(screen.getByText('Manifest imported')).toBeInTheDocument();
  });

  it('resets to the manifest tab when the modal is reopened', () => {
    const { rerenderModal } = renderModal({ ...tabInteractionProps, isOpen: true });

    fireEvent.click(screen.getByText('Manifest History'));
    expect(screen.getByRole('tab', { name: 'Manifest History' })).toHaveAttribute('aria-selected', 'true');

    rerenderModal({ isOpen: false });
    rerenderModal({ isOpen: true });

    expect(screen.getByRole('tab', { name: 'Manifest' })).toHaveAttribute('aria-selected', 'true');
  });

  it('resets to the default tab when the organization changes', () => {
    const { rerenderModal } = renderModal({
      ...tabInteractionProps,
      isOpen: true,
      organization: { id: 1 },
    });

    fireEvent.click(screen.getByText('Manifest History'));

    rerenderModal({
      isOpen: true,
      organization: { id: 2 },
    });

    expect(screen.getByRole('tab', { name: 'Manifest' })).toHaveAttribute('aria-selected', 'true');
  });
});
