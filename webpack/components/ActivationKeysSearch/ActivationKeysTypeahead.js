import React, { useMemo, useRef, useState } from 'react';
import PropTypes from 'prop-types';
import {
  Button,
  Label,
  LabelGroup,
  MenuToggle,
  Select,
  SelectList,
  SelectOption,
  TextInputGroup,
  TextInputGroupMain,
  TextInputGroupUtilities,
} from '@patternfly/react-core';
import { TimesIcon } from '@patternfly/react-icons';
import { sprintf, translate as __ } from 'foremanReact/common/I18n';

const CREATE_VALUE_PREFIX = 'create-activation-key:';
const NO_RESULTS_VALUE = 'no-results';

// Multiple typeahead with a create option (PF6 composable example). The react-templates
// MultiTypeaheadSelect can't create options, but activation keys may be typed by name.
const ActivationKeysTypeahead = ({
  options, selections, onChange, isDisabled, placeholder, ouiaId,
}) => {
  const [isOpen, setIsOpen] = useState(false);
  const [inputValue, setInputValue] = useState('');
  const [focusedIndex, setFocusedIndex] = useState(null);
  const textInputRef = useRef();
  const listboxId = `${ouiaId}-listbox`;

  const menuItems = useMemo(() => {
    const typed = inputValue.trim();
    const filter = typed.toLowerCase();
    const items = options
      .filter(option => option.toLowerCase().includes(filter))
      .map(option => ({ value: option, label: option }));
    const exists = options.some(option => option.toLowerCase() === filter);
    if (typed && !exists && !selections.includes(typed)) {
      items.push({
        value: `${CREATE_VALUE_PREFIX}${typed}`,
        label: sprintf(__('Create "%s"'), typed),
        createdKey: typed,
      });
    }
    return items;
  }, [options, inputValue, selections]);

  const closeMenu = () => {
    setIsOpen(false);
    setFocusedIndex(null);
  };

  const toggleKey = key => onChange(selections.includes(key) ?
    selections.filter(selectedKey => selectedKey !== key) :
    [...selections, key]);

  const selectItem = (value) => {
    const item = menuItems.find(menuItem => menuItem.value === value);
    if (!item) return;
    toggleKey(item.createdKey ?? item.value);
    setInputValue('');
    closeMenu();
    if (textInputRef.current) textInputRef.current.focus();
  };

  const onInputKeyDown = (event) => {
    const lastIndex = menuItems.length - 1;
    switch (event.key) {
    case 'ArrowDown':
      event.preventDefault();
      setIsOpen(true);
      setFocusedIndex(index => (index === null || index >= lastIndex ? 0 : index + 1));
      break;
    case 'ArrowUp':
      event.preventDefault();
      setIsOpen(true);
      setFocusedIndex(index => (index === null || index <= 0 ? lastIndex : index - 1));
      break;
    case 'Enter':
      event.preventDefault();
      if (isOpen && focusedIndex !== null && menuItems[focusedIndex]) {
        selectItem(menuItems[focusedIndex].value);
      } else {
        setIsOpen(!isOpen);
      }
      break;
    default:
      break;
    }
  };

  const focusedItem = focusedIndex !== null ? menuItems[focusedIndex] : null;
  const optionId = value => `${ouiaId}-option-${value}`;

  const toggle = toggleRef => (
    <MenuToggle
      ref={toggleRef}
      variant="typeahead"
      ouiaId={ouiaId}
      aria-label={__('Activation keys menu toggle')}
      onClick={() => setIsOpen(!isOpen)}
      isExpanded={isOpen}
      isDisabled={isDisabled}
      isFullWidth
    >
      <TextInputGroup isPlain isDisabled={isDisabled}>
        <TextInputGroupMain
          value={inputValue}
          onClick={() => setIsOpen(!isOpen)}
          onChange={(_event, value) => {
            setInputValue(value);
            setFocusedIndex(null);
            setIsOpen(true);
          }}
          onKeyDown={onInputKeyDown}
          innerRef={textInputRef}
          placeholder={placeholder}
          aria-label={__('Activation keys')}
          autoComplete="off"
          role="combobox"
          isExpanded={isOpen}
          aria-controls={listboxId}
          {...(focusedItem && { 'aria-activedescendant': optionId(focusedItem.value) })}
        >
          <LabelGroup aria-label={__('Selected activation keys')}>
            {selections.map(key => (
              <Label
                key={key}
                variant="outline"
                onClose={(event) => {
                  event.stopPropagation();
                  toggleKey(key);
                }}
              >
                {key}
              </Label>
            ))}
          </LabelGroup>
        </TextInputGroupMain>
        {!isDisabled && (selections.length > 0 || inputValue) && (
          <TextInputGroupUtilities>
            <Button
              variant="plain"
              aria-label={__('Clear input value')}
              icon={<TimesIcon />}
              onClick={() => {
                setInputValue('');
                onChange([]);
                if (textInputRef.current) textInputRef.current.focus();
              }}
            />
          </TextInputGroupUtilities>
        )}
      </TextInputGroup>
    </MenuToggle>
  );

  return (
    <Select
      role="listbox"
      ouiaId={`${ouiaId}-menu`}
      isOpen={isOpen}
      selected={selections}
      onSelect={(_event, value) => value !== NO_RESULTS_VALUE && selectItem(value)}
      onOpenChange={open => !open && closeMenu()}
      toggle={toggle}
      variant="typeahead"
      isScrollable
    >
      <SelectList isAriaMultiselectable id={listboxId}>
        {menuItems.length ? menuItems.map((item, index) => (
          <SelectOption
            key={item.value}
            id={optionId(item.value)}
            value={item.value}
            isFocused={index === focusedIndex}
          >
            {item.label}
          </SelectOption>
        )) : (
          <SelectOption value={NO_RESULTS_VALUE} isAriaDisabled>
            {sprintf(__('No results found for "%s"'), inputValue)}
          </SelectOption>
        )}
      </SelectList>
    </Select>
  );
};

ActivationKeysTypeahead.propTypes = {
  options: PropTypes.arrayOf(PropTypes.string).isRequired,
  selections: PropTypes.arrayOf(PropTypes.string).isRequired,
  onChange: PropTypes.func.isRequired,
  isDisabled: PropTypes.bool,
  placeholder: PropTypes.string,
  ouiaId: PropTypes.string.isRequired,
};

ActivationKeysTypeahead.defaultProps = {
  isDisabled: false,
  placeholder: '',
};

export default ActivationKeysTypeahead;
