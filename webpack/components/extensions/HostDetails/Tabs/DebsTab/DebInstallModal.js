import React, { useMemo, useState } from 'react';
import {
  Modal,
  Button,
  ToolbarItem,
} from '@patternfly/react-core';
import {
  Dropdown,
  DropdownItem,
  DropdownToggle,
  DropdownDirection,
  DropdownToggleAction,
} from '@patternfly/react-core/deprecated';
import { CaretDownIcon, CaretUpIcon } from '@patternfly/react-icons';
import { FormattedMessage } from 'react-intl';
import { noop } from 'foremanReact/common/helpers';
import { translate as __ } from 'foremanReact/common/I18n';
import { urlBuilder } from 'foremanReact/common/urlHelpers';
import TableIndexPage from 'foremanReact/components/PF4/TableIndexPage/TableIndexPage';
import { useTableIndexAPIResponse } from 'foremanReact/components/PF4/TableIndexPage/Table/TableIndexHooks';
import { getPageStats } from 'foremanReact/components/PF4/TableIndexPage/Table/helpers';
import { useBulkSelect } from 'foremanReact/components/PF4/TableIndexPage/Table/TableHooks';
import { RowSelectTd } from 'foremanReact/components/PF4/TableIndexPage/RowSelectTd';
import SelectAllCheckbox from 'foremanReact/components/PF4/TableIndexPage/Table/SelectAllCheckbox';
import PropTypes from 'prop-types';
import katelloApi, { foremanApi } from '../../../../../services/api';
import { hostInstallableDebsKey } from './InstallableDebsConstants';
import './DebInstallModal.scss';
import { katelloPackageInstallBySearchUrl, katelloPackageInstallUrl } from '../customizedRexUrlHelpers';

const InstallDropdown = ({
  isDisabled, installViaRex,
  bulkCustomizedRexUrl,
}) => {
  const [isActionOpen, setIsActionOpen] = useState(false);
  const onActionSelect = () => {
    setIsActionOpen(false);
  };
  const onActionToggle = () => {
    setIsActionOpen(prev => !prev);
  };

  const dropdownItems = [
    <DropdownItem key="install-rex" ouiaId="install-rex" component="button" onClick={installViaRex}>
      {__('Install via remote execution')}
    </DropdownItem>,
    <DropdownItem
      key="install-customized-rex"
      ouiaId="install-customized-rex"
      component="a"
      href={bulkCustomizedRexUrl}
      onClick={onActionSelect}
    >
      {__('Install via customized remote execution')}
    </DropdownItem>,
  ];

  return (
    <Dropdown
      ouiaId="action-dropdown"
      direction={DropdownDirection.up}
      onSelect={onActionSelect}
      toggle={
        <DropdownToggle
          ouiaId="install-action-toggle"
          isDisabled={isDisabled}
          splitButtonItems={[
            <DropdownToggleAction key="install" onClick={installViaRex}>
              Install
            </DropdownToggleAction>,
          ]}
          splitButtonVariant="action"
          toggleVariant="primary"
          toggleIndicator={isActionOpen ? CaretUpIcon : CaretDownIcon}
          onToggle={onActionToggle}
        />
      }
      isOpen={isActionOpen}
      dropdownItems={dropdownItems}
    />
  );
};

InstallDropdown.propTypes = {
  isDisabled: PropTypes.bool,
  installViaRex: PropTypes.func,
  bulkCustomizedRexUrl: PropTypes.string,
};

InstallDropdown.defaultProps = {
  isDisabled: false,
  installViaRex: noop,
  bulkCustomizedRexUrl: '',
};

const DebInstallModal = ({
  isOpen, closeModal, hostId, hostName, triggerPackageInstall,
}) => {
  const apiUrl = katelloApi.getApiUrl('/debs');
  const apiOptions = useMemo(() => ({
    key: hostInstallableDebsKey(hostId),
    params: {
      host_id: hostId,
      per_page: 20,
      page: 1,
      packages_restrict_not_installed: true,
      packages_restrict_applicable: false,
    },
  }), [hostId]);

  const response = useTableIndexAPIResponse({
    apiUrl,
    apiOptions,
    defaultParams: apiOptions.params,
  });
  const { response: { results, ...metadata } = {} } = response;
  // Keep the host scope when TableIndexPage updates params for search/pagination.
  const tableResponse = {
    ...response,
    setAPIOptions: options => response.setAPIOptions({
      ...options,
      params: { ...apiOptions.params, ...(options.params || {}) },
    }),
  };

  const {
    updateSearchQuery,
    isSelected,
    selectOne,
    selectPage,
    selectAll,
    selectNone,
    fetchBulkParams,
    selectedCount,
    selectedResults,
    areAllRowsOnPageSelected,
    areAllRowsSelected,
  } = useBulkSelect({ results, metadata });

  const columns = {
    name: {
      title: __('Package'),
      wrapper: ({ deb_id: debId, name: packageName }) => (debId
        ? <a href={urlBuilder(`debs/${debId}`, '')}>{packageName}</a>
        : packageName),
      isSorted: false,
      weight: 60,
    },
    version: {
      title: __('Version'),
      wrapper: ({ version }) => version,
      isSorted: false,
      weight: 40,
    },
  };

  const { pageRowCount } = getPageStats({
    total: Number(metadata.subtotal ?? 0),
    page: Number(metadata.page ?? 1),
    perPage: Number(metadata.per_page ?? 20),
  });

  const selectionToolbar = (
    <ToolbarItem key="selectAll">
      <SelectAllCheckbox
        selectedCount={selectedCount}
        pageRowCount={pageRowCount}
        totalCount={Number(metadata.selectable ?? metadata.subtotal ?? 0)}
        areAllRowsOnPageSelected={areAllRowsOnPageSelected()}
        areAllRowsSelected={areAllRowsSelected()}
        selectAll={selectAll}
        selectPage={selectPage}
        selectNone={selectNone}
      />
    </ToolbarItem>
  );

  const selectedPackageNames = () => selectedResults.map(({ name }) => name);

  const installViaRex = () => {
    triggerPackageInstall(fetchBulkParams());
    selectNone();
    closeModal();
  };

  const bulkCustomizedRexUrl = selectedCount ?
    katelloPackageInstallBySearchUrl({ hostname: hostName, search: fetchBulkParams() }) :
    '#';
  const simpleBulkCustomizedRexUrl
    = katelloPackageInstallUrl({ hostname: hostName, packages: selectedPackageNames() });
  const enableSimpleRexUrl = !!selectedResults.length;

  const modalActions = ([
    <InstallDropdown
      key="install"
      isDisabled={!selectedCount}
      installViaRex={installViaRex}
      bulkCustomizedRexUrl={enableSimpleRexUrl ? simpleBulkCustomizedRexUrl : bulkCustomizedRexUrl}
    />,
    <Button key="cancel" ouiaId="cancel-button" variant="link" onClick={closeModal}>
      Cancel
    </Button>,
  ]);

  return (
    <Modal
      isOpen={isOpen}
      onClose={closeModal}
      title={__('Install packages')}
      width="50%"
      actions={modalActions}
      id="deb-install-modal"
      ouiaId="deb-install-modal"
    >
      <FormattedMessage
        className="deb-install-modal-blurb"
        id="deb-install-modal-blurb"
        defaultMessage={__('Select packages to install to the host {hostName}.')}
        values={{
          hostName: <strong>{hostName}</strong>,
        }}
      />
      <TableIndexPage
        apiUrl={apiUrl}
        apiOptions={apiOptions}
        replacementResponse={tableResponse}
        columns={columns}
        showCheckboxes
        rowSelectTd={RowSelectTd}
        selectOne={selectOne}
        isSelected={isSelected}
        idColumn="id"
        selectionToolbar={selectionToolbar}
        customSearchProps={{
          autocomplete: {
            url: foremanApi.getApiUrl(`/hosts/${hostId}/debs/auto_complete_search`),
          },
        }}
        searchable
        updateSearchQuery={updateSearchQuery}
        updateParamsByUrl={false}
        bookmarksPosition="right"
        ouiaId="host-package-install-table"
        emptyMessage={__('No packages available to install')}
      />
    </Modal>
  );
};

DebInstallModal.propTypes = {
  isOpen: PropTypes.bool.isRequired,
  closeModal: PropTypes.func.isRequired,
  hostId: PropTypes.number.isRequired,
  hostName: PropTypes.string.isRequired,
  triggerPackageInstall: PropTypes.func.isRequired,
};

export default DebInstallModal;
