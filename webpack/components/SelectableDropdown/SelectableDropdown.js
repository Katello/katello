import React, { useMemo } from 'react';
import PropTypes from 'prop-types';
import {
  Spinner,
  Level,
  LevelItem,
  Icon,
} from '@patternfly/react-core';
import { SimpleSelect } from '@patternfly/react-templates';
import { ErrorCircleOIcon } from '@patternfly/react-icons';


const SelectableDropdown = ({
  items, title, showTitle, selected, setSelected, loading, error, isDisabled,
}) => {
  const icon = () => {
    if (error) {
      return (
        <span aria-label={`${title} error`}>
          <Icon status="danger">
            <ErrorCircleOIcon />
          </Icon>
        </span>
      );
    }
    if (loading) return <span aria-label={`${title} spinner`}><Spinner size="sm" /></span>;
    return null;
  };
  const onSelect = (_event, selection) => setSelected(selection);

  const selectOptions = useMemo(() => items.map(item => ({
    value: item,
    content: item,
    'aria-label': `select ${item}`,
    selected: item === selected,
  })), [items, selected]);

  return (
    <Level>
      {showTitle &&
      <LevelItem>
        <label htmlFor={`select ${title}`} style={{ margin: '0px 5px' }}>
          {title}
        </label>
      </LevelItem>
      }
      <LevelItem aria-label={`select ${title} container`}>
        <SimpleSelect
          key="type-dropdown"
          initialOptions={selectOptions}
          onSelect={onSelect}
          placeholder={title}
          isDisabled={loading || error || isDisabled}
          toggleProps={{
            ouiaId: `select ${title}`,
            id: `select ${title}`,
            'aria-label': `select ${title}`,
            icon: icon(),
          }}
        />
      </LevelItem>
    </Level>
  );
};

SelectableDropdown.propTypes = {
  items: PropTypes.arrayOf(PropTypes.string).isRequired,
  title: PropTypes.string.isRequired,
  showTitle: PropTypes.bool,
  selected: PropTypes.string.isRequired,
  setSelected: PropTypes.func.isRequired,
  // If the items are loaded dynamically, you can pass in loading or error states
  loading: PropTypes.bool,
  error: PropTypes.bool,
  isDisabled: PropTypes.bool,
};

SelectableDropdown.defaultProps = {
  loading: false,
  error: false,
  showTitle: true,
  isDisabled: false,
};


export default SelectableDropdown;
