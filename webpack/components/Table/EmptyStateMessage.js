import React from 'react';
import {
  EmptyState,
  EmptyStateBody,
  EmptyStateVariant,
  Bullseye,
  Button, EmptyStateActions, EmptyStateFooter,
} from '@patternfly/react-core';
import PropTypes from 'prop-types';
import { translate as __ } from 'foremanReact/common/I18n';
import { CubeIcon, ExclamationCircleIcon, SearchIcon, CheckCircleIcon, PlusCircleIcon } from '@patternfly/react-icons';
import { useDispatch, useSelector } from 'react-redux';
import { selectSearchBarClearSearch } from '../extensions/SearchBar/SearchBarSelectors';

const katelloEmptyStateIcon = ({
  error, search, customIcon, happyIcon,
}) => {
  if (error) return ExclamationCircleIcon;
  if (search) return SearchIcon;
  if (happyIcon) return CheckCircleIcon;
  if (customIcon) return customIcon;
  return CubeIcon;
};

const katelloEmptyStateStatus = ({ error, happyIcon }) => {
  if (error) return 'danger';
  if (happyIcon) return 'success';
  return undefined;
};

const EmptyStateMessage = ({
  title, body, error, search,
  customIcon, happy, headingLevel, ...extraTableProps
}) => {
  let emptyStateTitle = title;
  let emptyStateBody = body;
  const {
    primaryActionTitle, showPrimaryAction, showSecondaryAction, showSecondaryActionButton,
    secondaryActionTitle, primaryActionLink, secondaryActionLink, searchIsActive, resetFilters,
    filtersAreActive, requestKey, primaryActionButton, secondaryActionTextOverride,
  } = extraTableProps;
  if (error) {
    if (error?.response?.data?.error) {
      const { response: { data: { error: { message, details } } } } = error;
      emptyStateTitle = message;
      emptyStateBody = details;
    } else if (error?.response?.status) {
      const { response: { status } } = error;
      emptyStateTitle = status;
      emptyStateBody = error?.response?.data?.message || __('Something went wrong! Please check server logs!');
    }
  }
  const defaultSecondaryActionText = searchIsActive ? __('Clear search') : __('Clear filters');
  const secondaryActionText = secondaryActionTextOverride || defaultSecondaryActionText;
  const dispatch = useDispatch();
  const clearSearch = useSelector(selectSearchBarClearSearch);
  const showSecondaryActionAnchor = showSecondaryAction && secondaryActionLink;
  const handleClick = () => {
    const shouldReload = (searchIsActive || filtersAreActive);
    if (searchIsActive) {
      clearSearch();
    }
    if (filtersAreActive || showSecondaryActionButton) {
      resetFilters();
    }
    if (shouldReload) {
      dispatch({
        type: `${requestKey}_REQUEST`,
        key: requestKey,
      });
    }
  };

  const actionButton = primaryActionButton ?? (
    <Button ouiaId="empty-state-primary-action-button" component="a" href={primaryActionLink}>
      {primaryActionTitle}
    </Button>
  );
  return (
    <Bullseye>
      <EmptyState
        headingLevel={headingLevel || 'h2'}
        titleText={emptyStateTitle}
        icon={katelloEmptyStateIcon({
          error: !!error,
          search: search && !showPrimaryAction,
          customIcon: PlusCircleIcon,
          happyIcon: happy,
        })}
        status={katelloEmptyStateStatus({ error: !!error, happyIcon: happy })}
        variant={happy ? EmptyStateVariant.xl : EmptyStateVariant.sm}
      >
        <EmptyStateBody>
          {emptyStateBody}
        </EmptyStateBody>
        <EmptyStateFooter>
          {showPrimaryAction && actionButton}
          {showSecondaryActionAnchor &&
          <EmptyStateActions>
            <Button variant="link" ouiaId="empty-state-secondary-action-link">
              {extraTableProps.secondaryActionTargetBlank ? (
                <a href={secondaryActionLink} target="_blank" rel="noreferrer" style={{ textDecoration: 'none' }} >{secondaryActionTitle}</a>
              ) : (
                <a href={secondaryActionLink} style={{ textDecoration: 'none' }} >{secondaryActionTitle}</a>
              )}
            </Button>
          </EmptyStateActions>
        }

          {(!showSecondaryActionAnchor &&
          (showSecondaryActionButton || searchIsActive || !!filtersAreActive)) &&
          <EmptyStateActions>
            <Button variant="link" onClick={handleClick} ouiaId="empty-state-secondary-action-router-link">
              {secondaryActionText}
            </Button>
          </EmptyStateActions>
        }
        </EmptyStateFooter>
      </EmptyState>
    </Bullseye>
  );
};


EmptyStateMessage.propTypes = {
  title: PropTypes.string,
  body: PropTypes.oneOfType([PropTypes.string, PropTypes.shape({})]),
  error: PropTypes.oneOfType([
    PropTypes.shape({}),
    PropTypes.string,
  ]),
  search: PropTypes.bool,
  customIcon: PropTypes.elementType,
  happy: PropTypes.bool,
  headingLevel: PropTypes.string,
  searchIsActive: PropTypes.bool,
  activeFilters: PropTypes.arrayOf(PropTypes.oneOfType([
    PropTypes.string,
    PropTypes.arrayOf(PropTypes.string),
  ])),
  defaultFilters: PropTypes.arrayOf(PropTypes.oneOfType([
    PropTypes.string,
    PropTypes.arrayOf(PropTypes.string),
  ])),
  // eslint-disable-next-line react/require-default-props
  resetFilters: (props, propName) => {
    if (props.showSecondaryActionButton || props.defaultFilters?.length
        || props.activeFilters?.length) {
      if (typeof props[propName] !== 'function') {
        return new Error(`A ${propName} function is required when using activeFilters, defaultFilters, or showSecondaryActionButton`);
      }
    }
    return null;
  },
  showPrimaryAction: PropTypes.bool,
  showSecondaryAction: PropTypes.bool,
  primaryActionButton: PropTypes.element,
};

EmptyStateMessage.defaultProps = {
  title: __('Unable to connect'),
  body: __('There was an error retrieving data from the server. Check your connection and try again.'),
  error: undefined,
  search: false,
  customIcon: undefined,
  happy: false,
  headingLevel: 'h2',
  searchIsActive: false,
  activeFilters: [],
  defaultFilters: [],
  showPrimaryAction: false,
  showSecondaryAction: false,
  primaryActionButton: undefined,
};

export default EmptyStateMessage;
