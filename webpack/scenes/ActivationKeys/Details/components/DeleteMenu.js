import React, {
  useState,
} from 'react';
import PropTypes from 'prop-types';
import {
  Split,
  Icon,
  Content,
  Dropdown,
  DropdownItem,
  DropdownList,
  MenuToggle,
} from '@patternfly/react-core';
import {
  UndoIcon,
  TrashIcon,
  EllipsisVIcon,
} from '@patternfly/react-icons';
import { noop } from 'foremanReact/common/helpers';
import { translate as __ } from 'foremanReact/common/I18n';

const DeleteMenu = ({ handleModalToggle, akId }) => {
  const [isOpen, setIsOpen] = useState(false);
  const onFocus = () => {
    const element = document.getElementById('toggle-kebab');
    element.focus();
  };
  const onSelect = () => {
    setIsOpen(false);
    onFocus();
  };
  const dropdownItems = [
    <DropdownItem
      ouiaId="delete-menu-option"
      aria-label="delete-link"
      key="delete-link"
      onClick={handleModalToggle}
    >
      <Split hasGutter>
        <Icon>
          <TrashIcon />
        </Icon>
        <Content component="p" ouiaId="delete-text">
          {__('Delete')}
        </Content>
      </Split>
    </DropdownItem>,
    <DropdownItem
      ouiaId="ak-legacy-ui"
      key="ak-legacy-ui-link"
      href={`../../../activation_keys/${akId}`}
    >
      <Split hasGutter>
        <Icon>
          <UndoIcon />
        </Icon>
        <Content component="p" ouiaId="delete-text">
          {__('Legacy UI')}
        </Content>
      </Split>
    </DropdownItem>];
  return (
    <Dropdown
      containerOuiaId="dekete-action"
      onSelect={onSelect}
      popperProps={{ position: 'right' }}
      isOpen={isOpen}
      onOpenChange={setIsOpen}
      toggle={toggleRef => (
        <MenuToggle
          ref={toggleRef}
          variant="plain"
          id="toggle-kebab"
          aria-label="delete-toggle"
          onClick={() => setIsOpen(prev => !prev)}
          isExpanded={isOpen}
          icon={<EllipsisVIcon />}
        />
      )}
    >
      <DropdownList>
        {dropdownItems}
      </DropdownList>
    </Dropdown>
  );
};

DeleteMenu.propTypes = {
  handleModalToggle: PropTypes.func,
  akId: PropTypes.string.isRequired,
};

DeleteMenu.defaultProps = {
  handleModalToggle: noop,
};

export default DeleteMenu;

