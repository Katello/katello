import React, { useState, useEffect, useCallback, useMemo } from 'react';
import PropTypes from 'prop-types';
import { useSelector, useDispatch } from 'react-redux';
import { FormattedMessage } from 'react-intl';
import {
  Button,
  Alert,
  Content,
  ActionList,
  ActionListItem,
  ToolbarItem,
  Dropdown,
  DropdownItem,
  DropdownList,
  MenuToggle,
  MenuToggleAction,
} from '@patternfly/react-core';
import { Modal } from '@patternfly/react-core/deprecated';
import { Td } from '@patternfly/react-table';
import { ExclamationTriangleIcon } from '@patternfly/react-icons';
import { translate as __ } from 'foremanReact/common/I18n';
import { useAPI } from 'foremanReact/common/hooks/API/APIHooks';
import TableIndexPage from 'foremanReact/components/PF/TableIndexPage/TableIndexPage';
import SelectAllCheckbox from 'foremanReact/components/PF/TableIndexPage/Table/SelectAllCheckbox';
import { getPageStats } from 'foremanReact/components/PF/TableIndexPage/Table/helpers';
import { useBulkSelect } from 'foremanReact/components/PF/TableIndexPage/Table/TableHooks';
import { resolveBulkTraces } from './BulkManageTracesActions';
import { BULK_TRACES_KEY } from './BulkManageTracesConstants';
import { resolveTraceUrl } from '../../../HostDetails/Tabs/customizedRexUrlHelpers';
import { foremanApi } from '../../../../../services/api';

const containsStaticType = (results = []) => results.some(result => result.app_type === 'static');

// Custom RowSelectTd that disables checkboxes for non-selectable rows (session type)
const TracesRowSelectTd = ({
  rowData,
  selectOne,
  isSelected,
  idColumnName = 'id',
}) => (
  <Td
    select={{
      rowIndex: rowData[idColumnName],
      onSelect: (_event, isSelecting) => {
        selectOne(isSelecting, rowData[idColumnName], rowData);
      },
      isSelected: isSelected(rowData[idColumnName]),
      isDisabled: rowData.app_type === 'session',
    }}
  />
);

TracesRowSelectTd.propTypes = {
  rowData: PropTypes.shape({
    id: PropTypes.number,
    app_type: PropTypes.string,
  }).isRequired,
  selectOne: PropTypes.func.isRequired,
  isSelected: PropTypes.func.isRequired,
  idColumnName: PropTypes.string,
};

TracesRowSelectTd.defaultProps = {
  idColumnName: 'id',
};

const BulkManageTracesModal = ({
  isOpen,
  closeModal,
  selectedCount: hostsSelectedCount,
  orgId,
  fetchBulkParams,
  refreshTableData,
}) => {
  const dispatch = useDispatch();
  const [isBulkActionOpen, setIsBulkActionOpen] = useState(false);
  const toggleBulkAction = () => setIsBulkActionOpen(prev => !prev);

  const bulkTracesUrl = foremanApi.getApiUrl('/hosts/bulk/traces');

  // Get API state from Redux - includes both response and status
  const apiState = useSelector(state => state.API?.[BULK_TRACES_KEY]);
  const apiResponse = apiState?.response;
  const apiStatus = apiState?.status;

  // Memoize the bulk traces params to keep them stable
  const bulkTracesParams = useMemo(() => {
    if (!isOpen || !fetchBulkParams) return {};
    const searchQuery = fetchBulkParams();
    return {
      organization_id: orgId,
      included: {
        search: searchQuery,
      },
      per_page: 5,
    };
  }, [isOpen, fetchBulkParams, orgId]);

  // Fetch traces when modal opens using Foreman's useAPI hook
  // Only activate useAPI when we have valid params AND search is defined
  // Wait for search to be populated (empty string "" is valid - matches all hosts)
  const hasValidSearch = bulkTracesParams.included?.search !== undefined;
  const hasValidParams = isOpen &&
    !!bulkTracesParams.organization_id &&
    hasValidSearch;

  // Track whether we've set the params (to avoid activating method before params are set)
  const [paramsReady, setParamsReady] = useState(false);
  const shouldActivateAPI = hasValidParams && paramsReady;

  const { setAPIOptions } = useAPI(
    shouldActivateAPI ? 'post' : null,
    bulkTracesUrl,
    {
      key: BULK_TRACES_KEY,
    },
  );

  // Set params first, THEN mark as ready to activate
  useEffect(() => {
    if (hasValidParams && !paramsReady) {
      setAPIOptions({ params: bulkTracesParams });
      setParamsReady(true);
    } else if (!hasValidParams && paramsReady) {
      // Reset when modal closes
      setParamsReady(false);
    }
  }, [hasValidParams, paramsReady, bulkTracesParams, setAPIOptions]);

  // Wrap setAPIOptions to merge pagination params with bulkTracesParams
  const wrappedSetAPIOptions = useCallback((options) => {
    // Only make request if we have valid bulkTracesParams (organization_id AND search is defined)
    if (!bulkTracesParams.organization_id || bulkTracesParams.included?.search === undefined) {
      return;
    }
    const mergedParams = {
      ...bulkTracesParams,
      ...(options.params || {}),
    };
    setAPIOptions({ ...options, params: mergedParams });
  }, [bulkTracesParams, setAPIOptions]);

  // Wrap replacementResponse in the structure that TableIndexPage expects from useAPI
  // Always provide when modal is open to prevent TableIndexPage from making its own GET request
  const replacementResponse = isOpen ? {
    response: apiResponse || {},
    status: apiStatus || 'PENDING',
    setAPIOptions: wrappedSetAPIOptions,
  } : undefined;

  const {
    results = [], total = 0, per_page: perPage = 7, page = 1, subtotal = 0,
  } = apiResponse || {};

  const {
    selectOne,
    isSelected,
    selectedCount: tracesSelectedCount,
    selectPage,
    selectAll,
    selectNone,
    areAllRowsSelected,
    areAllRowsOnPageSelected,
    selectedResults,
    selectAllMode,
    fetchBulkParams: fetchTracesBulkParams,
    hasInteracted,
  } = useBulkSelect({
    results,
    metadata: apiResponse || { total: 0, subtotal: 0, selectable: 0 },
    isSelectable: result => result.app_type !== 'session',
    initialSearchQuery: '',
  });

  // When in selectAllMode, we may not have all results loaded, so be conservative
  const willRestartHost = selectAllMode || containsStaticType(selectedResults);

  const handleModalClose = () => {
    selectNone();
    closeModal();
  };

  const handleRestart = () => {
    const traceSearch = fetchTracesBulkParams();
    dispatch(resolveBulkTraces({
      traceSearch,
      bulkParams: {
        organization_id: orgId,
        included: {
          search: fetchBulkParams(),
        },
      },
    }));
    refreshTableData();
    handleModalClose();
  };

  const customizedRexUrl = () => {
    if (tracesSelectedCount === 0) return '#';
    const traceSearch = fetchTracesBulkParams();
    return resolveTraceUrl({
      hostSearch: fetchBulkParams(),
      search: traceSearch,
    });
  };

  const dropdownItems = [
    <DropdownItem
      isDisabled={tracesSelectedCount === 0}
      aria-label="bulk_rex_customized"
      ouiaId="bulk_rex_customized"
      key="bulk_rex_customized"
      component="a"
      to={customizedRexUrl()}
    >
      {__('Customize and restart')}
    </DropdownItem>,
  ];

  const primaryButtonText = willRestartHost
    ? __('Reboot hosts')
    : (
      <FormattedMessage
        defaultMessage="{count, plural, one {Restart} other {Restart}}"
        values={{ count: hostsSelectedCount }}
        id="bulk-traces-restart-button"
      />
    );

  const modalActions = [
    <ActionList key="action-list" isIconList>
      <ActionListItem>
        <Dropdown
          aria-label="bulk_restart_dropdown"
          containerOuiaId="bulk_restart_dropdown"
          popperProps={{ direction: 'up' }}
          isOpen={isBulkActionOpen}
          onSelect={() => setIsBulkActionOpen(false)}
          onOpenChange={setIsBulkActionOpen}
          toggle={toggleRef => (
            <MenuToggle
              ref={toggleRef}
              variant="primary"
              aria-label="bulk_restart"
              ouiaId="bulk_restart"
              isDisabled={tracesSelectedCount === 0}
              onClick={toggleBulkAction}
              isExpanded={isBulkActionOpen}
              splitButtonItems={[
                <MenuToggleAction
                  key="action"
                  onClick={handleRestart}
                  isDisabled={tracesSelectedCount === 0}
                >
                  {primaryButtonText}
                </MenuToggleAction>,
              ]}
            />
          )}
        >
          <DropdownList>
            {dropdownItems}
          </DropdownList>
        </Dropdown>
      </ActionListItem>
    </ActionList>,
    <Button
      key="cancel"
      ouiaId="bulk-manage-traces-modal-cancel-button"
      variant="link"
      onClick={handleModalClose}
    >
      {__('Cancel')}
    </Button>,
  ];

  const pageStats = getPageStats({ total: subtotal, page, perPage });
  const selectionToolbar = (
    <ToolbarItem key="selectAll">
      <SelectAllCheckbox
        {...{
          selectNone,
          selectPage,
          selectedCount: tracesSelectedCount,
          pageRowCount: pageStats.pageRowCount,
          areAllRowsSelected,
          areAllRowsOnPageSelected,
        }}
        selectAll={selectAll}
        totalCount={total}
        areAllRowsOnPageSelected={areAllRowsOnPageSelected()}
        areAllRowsSelected={areAllRowsSelected()}
      />
    </ToolbarItem>
  );

  const columns = {
    application: {
      title: __('Application'),
      isSorted: true,
      weight: 30,
    },
    host: {
      title: __('Host'),
      isSorted: true,
      weight: 30,
    },
    app_type: {
      title: __('Type'),
      weight: 15,
    },
    helper: {
      title: __('Helper'),
      wrapper: ({ app_type: appType, helper }) => (
        <>
          {appType === 'static' && (
            <ExclamationTriangleIcon
              aria-label={__('Reboot required')}
              title={__('This application requires a host reboot')}
            />
          )}{' '}
          {helper}
        </>
      ),
      weight: 25,
    },
  };

  // Minimal customSearchProps to satisfy TableIndexPage's search bar requirements
  const customSearchProps = {
    controller: 'katello_host_tracer',
    autocomplete: {
      id: 'searchBar-traces',
      url: foremanApi.getApiUrl('/hosts/bulk/traces/auto_complete_search'),
      searchQuery: '',
      apiParams: { organization_id: orgId },
    },
  };

  return (
    <Modal
      isOpen={isOpen}
      onClose={handleModalClose}
      onEscapePress={handleModalClose}
      title={__('Restart applications')}
      width="50%"
      position="top"
      actions={modalActions}
      id="bulk-manage-traces-modal"
      key="bulk-manage-traces-modal"
      ouiaId="bulk-manage-traces-modal"
    >
      <Content component="p" ouiaId="bulk-manage-traces-description">
        <FormattedMessage
          defaultMessage="Tracer has identified applications on {hosts} that need to be restarted to fully apply system patches. Select the applications you want to restart below."
          values={{
            hosts: (
              <strong>
                <FormattedMessage
                  defaultMessage="{count, plural, one {# selected host} other {# selected hosts}}"
                  values={{ count: hostsSelectedCount }}
                  id="bulk-traces-selected-hosts"
                />
              </strong>
            ),
          }}
          id="bulk-manage-traces-description-i18n"
        />
      </Content>
      {willRestartHost && (
        <Alert
          isInline
          variant="warning"
          ouiaId="hosts-will-reboot-alert"
          title={__('At least one of the selected items requires the hosts to reboot')}
          style={{ marginTop: '1rem', marginBottom: '1rem' }}
        />
      )}
      {tracesSelectedCount === 0 && hasInteracted && results.length > 0 && (
        <Alert
          ouiaId="no-traces-selected-alert"
          variant="info"
          isInline
          title={__('Select at least one trace.')}
          style={{ marginBottom: '1rem' }}
        />
      )}
      {isOpen && (
        <TableIndexPage
          columns={columns}
          showCheckboxes
          apiUrl={bulkTracesUrl}
          apiOptions={{ key: BULK_TRACES_KEY }}
          customSearchProps={customSearchProps}
          creatable={false}
          replacementResponse={replacementResponse}
          selectionToolbar={selectionToolbar}
          rowSelectTd={TracesRowSelectTd}
          selectOne={selectOne}
          isSelected={isSelected}
          isRowSelectable={result => result.app_type !== 'session'}
          updateParamsByUrl={false}
          emptyMessage={__('The selected hosts do not show any applications needing restart.')}
        />
      )}
    </Modal>
  );
};

BulkManageTracesModal.propTypes = {
  isOpen: PropTypes.bool,
  closeModal: PropTypes.func,
  selectedCount: PropTypes.number.isRequired,
  orgId: PropTypes.number.isRequired,
  fetchBulkParams: PropTypes.func.isRequired,
  refreshTableData: PropTypes.func,
};

BulkManageTracesModal.defaultProps = {
  isOpen: false,
  closeModal: () => {},
  refreshTableData: () => {},
};

export default BulkManageTracesModal;
