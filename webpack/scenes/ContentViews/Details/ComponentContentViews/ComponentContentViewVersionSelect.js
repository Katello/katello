import React, { useMemo } from 'react';
import PropTypes from 'prop-types';
import { translate as __ } from 'foremanReact/common/I18n';
import { LabeledTypeaheadSelect } from 'foremanReact/components/common/LabeledTypeaheadSelect';

const ComponentContentViewVersionSelect = ({
  versions, selected, onSelect, onClear, isDisabled, ouiaId, toggleProps,
}) => {
  const versionOptions = useMemo(() => versions.map(version => ({
    value: version.id,
    label: `${__('Version')} ${version.version}${__(` (${version.published_at_words} ago)`)}`,
    description: version.description,
  })), [versions]);
  const selectedLabel = versionOptions.find(option => option.value === selected)?.label ?? '';

  return (
    <LabeledTypeaheadSelect
      ouiaId={ouiaId}
      toggleId={toggleProps.id}
      toggleAriaLabel={toggleProps['aria-label'] ?? __('Version')}
      inputAriaLabel={__('Version')}
      options={versionOptions}
      selectedLabel={selectedLabel}
      onSelect={value => onSelect(undefined, value)}
      onClear={onClear}
      isDisabled={isDisabled}
      placeholder={__('Select a version')}
      maxMenuHeight="20rem"
      toggleWidth="100%"
    />
  );
};

ComponentContentViewVersionSelect.propTypes = {
  versions: PropTypes.arrayOf(PropTypes.shape({
    id: PropTypes.number.isRequired,
    version: PropTypes.string,
    description: PropTypes.string,
    published_at_words: PropTypes.string,
  })).isRequired,
  selected: PropTypes.number,
  onSelect: PropTypes.func.isRequired,
  onClear: PropTypes.func.isRequired,
  isDisabled: PropTypes.bool,
  ouiaId: PropTypes.string.isRequired,
  toggleProps: PropTypes.shape({
    id: PropTypes.string,
    'aria-label': PropTypes.string,
  }),
};

ComponentContentViewVersionSelect.defaultProps = {
  selected: null,
  isDisabled: false,
  toggleProps: {},
};

export default ComponentContentViewVersionSelect;
