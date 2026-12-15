import React, { useMemo } from 'react';
import { translate as __ } from 'foremanReact/common/I18n';
import { LabeledTypeaheadSelect } from 'foremanReact/components/common/LabeledTypeaheadSelect';
import PropTypes from 'prop-types';

const ContentViewSelect = ({
  headerText,
  selectOptions,
  selected,
  onSelect,
  onClear,
  placeholderText,
  isDisabled,
  popperProps,
  maxMenuHeight,
  toggleWidth,
  ouiaId,
  toggleProps,
}) => {
  const options = useMemo(() => selectOptions.map(({ content, ...option }) => ({
    ...option,
    label: String(content),
  })), [selectOptions]);
  const selectedLabel = options.find(option => option.value === selected)?.label ?? '';

  return (
    <div style={{ marginTop: '1em' }}>
      <h3>{headerText}</h3>
      <LabeledTypeaheadSelect
        ouiaId={ouiaId}
        toggleId={toggleProps.id ?? 'selectCV'}
        toggleAriaLabel={toggleProps['aria-label'] ?? 'selectCV'}
        inputAriaLabel={__('Content view')}
        options={options}
        selectedLabel={selectedLabel}
        onSelect={value => onSelect(undefined, value)}
        onClear={onClear}
        placeholder={placeholderText}
        isDisabled={isDisabled}
        popperProps={popperProps}
        maxMenuHeight={maxMenuHeight}
        toggleWidth={toggleWidth}
      />
    </div>
  );
};

ContentViewSelect.propTypes = {
  headerText: PropTypes.string,
  selectOptions: PropTypes.arrayOf(PropTypes.shape({
    value: PropTypes.oneOfType([PropTypes.string, PropTypes.number]).isRequired,
    content: PropTypes.oneOfType([PropTypes.string, PropTypes.number]).isRequired,
    icon: PropTypes.node,
    description: PropTypes.node,
  })),
  selected: PropTypes.oneOfType([PropTypes.string, PropTypes.number]),
  onSelect: PropTypes.func.isRequired,
  onClear: PropTypes.func.isRequired,
  placeholderText: PropTypes.string,
  isDisabled: PropTypes.bool,
  popperProps: PropTypes.shape({}),
  maxMenuHeight: PropTypes.string,
  toggleWidth: PropTypes.string,
  ouiaId: PropTypes.string,
  toggleProps: PropTypes.shape({
    id: PropTypes.string,
    'aria-label': PropTypes.string,
  }),
};

ContentViewSelect.defaultProps = {
  headerText: __('Select content view'),
  selectOptions: [],
  selected: null,
  placeholderText: __('Select a content view'),
  isDisabled: false,
  popperProps: undefined,
  maxMenuHeight: '20rem',
  toggleWidth: undefined,
  ouiaId: 'select-content-view',
  toggleProps: {},
};

export default ContentViewSelect;
