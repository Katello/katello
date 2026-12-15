import React, { useContext, useState } from 'react';
import { translate as __ } from 'foremanReact/common/I18n';
import { FormattedMessage } from 'react-intl';
import {
  TreeView,
  Button,
  Content,
  ContentVariants,
  Flex,
  FlexItem,
  useWizardContext,
  Dropdown,
  DropdownItem,
  DropdownList,
  MenuToggle,
} from '@patternfly/react-core';

import { BulkErrataWizardContext } from './BulkErrataWizard';

export const dropdownOptions = [
  __('via remote execution'),
  __('via customized remote execution'),
];

export const BulkErrataReview = () => {
  const { goToStepById } = useWizardContext();
  const {
    finishButtonText,
    selectedRexOption,
    setSelectedRexOption,
    finishButtonLoading,
    errataBulkSelect: {
      selectedResults: selectedErrataResults,
      selectedCount: currentSelectedErrataCount,
      areAllRowsSelected: allErrataSelected,
      searchQuery: errataSearchQuery,
    },
    hostsBulkSelect: {
      selectedCount: currentSelectedHostsCount,
    },
  } = useContext(BulkErrataWizardContext);
  const [isDropdownOpen, setIsDropdownOpen] = useState(false);
  const toggleDropdownOpen = () => setIsDropdownOpen(prev => !prev);
  const handleSelect = () => {
    setIsDropdownOpen(false);
  };

  const dropdownItems = dropdownOptions.map(text => (
    <DropdownItem key={`option_${text}`} ouiaId={`option_${text}`} onClick={() => setSelectedRexOption(text)}>{text}</DropdownItem>
  ));

  const treeViewTitle = __('Errata to apply');
  const treeViewData = [
    {
      name: treeViewTitle,
      id: 'errata-treeview-title',
      customBadgeContent: allErrataSelected() && errataSearchQuery === '' ? 'All' : currentSelectedErrataCount,
      children: allErrataSelected() ? undefined :
        selectedErrataResults.map(({ id, name, errata_id: errataId }) => ({
          name: `${errataId}: ${name}`,
          id,
          key: id,
        })),
      action: (
        <Button
          ouiaId="link-to-errata-wizard-step-2"
          variant="link"
          type="button"
          aria-label="Edit errata list"
          onClick={() => goToStepById('mew-step-1')}
        >
          {__('Edit')}
        </Button>
      ),
      actionProps: {
        'aria-label': 'Edit errata list',
      },
    },
  ];

  const hostTreeViewData = [
    {
      name: __('Hosts'),
      id: 'errata-host-treeview-title',
      customBadgeContent: currentSelectedHostsCount,
      expandedIcon: null,
      action: (
        <Button
          ouiaId="link-to-errata-wizard-step-3"
          variant="link"
          type="button"
          aria-label="Edit host selection"
          onClick={() => goToStepById('mew-step-3')}
        >
          {__('Edit')}
        </Button>
      ),
      actionProps: {
        'aria-label': 'Edit host selection',
      },
    },
  ];

  return (
    <>
      <Content ouiaId="mew-step-3-header" component={ContentVariants.h3}>
        {__('Review')}
      </Content>
      <Content ouiaId="mew-step-3-content" component={ContentVariants.p}>
        <FormattedMessage
          id="bulkErrataReviewContent"
          defaultMessage={__('Review and then click {submitBtnText}.')}
          values={{
            submitBtnText: <strong>{finishButtonText}</strong>,
          }}
        />
      </Content>
      <div style={{ width: '70%', maxHeight: '50%', marginBottom: '2rem' }}>
        <TreeView
          data={treeViewData}
          aria-label={treeViewTitle}
          hasBadges
        />
        <TreeView
          data={hostTreeViewData}
          aria-label={__('Hosts')}
          hasBadges
        />
      </div>
      <Flex direction={{ default: 'row' }}>
        <FlexItem>
          <Content ouiaId="mew-step-3-content" component={ContentVariants.p}>
            <FormattedMessage
              id="bulkErrataReviewContent"
              defaultMessage={__('Selected errata will be applied on {hostCount} hosts')}
              values={{
                hostCount: currentSelectedHostsCount,
              }}
            />
          </Content>
        </FlexItem>
        <FlexItem>
          <Dropdown
            containerOuiaId="bulk-errata-wizard-dropdown"
            onSelect={handleSelect}
            popperProps={{ appendTo: 'inline' }}
            isOpen={isDropdownOpen}
            onOpenChange={setIsDropdownOpen}
            toggle={toggleRef => (
              <MenuToggle
                ref={toggleRef}
                id="toggle-bulk-errata-wizard-dropdown"
                ouiaId="bulk-errata-wizard-dropdown-toggle"
                isDisabled={finishButtonLoading}
                onClick={toggleDropdownOpen}
                isExpanded={isDropdownOpen}
              >
                {selectedRexOption}
              </MenuToggle>
            )}
          >
            <DropdownList>
              {dropdownItems}
            </DropdownList>
          </Dropdown>
        </FlexItem>
      </Flex>
    </>
  );
};

export default BulkErrataReview;
